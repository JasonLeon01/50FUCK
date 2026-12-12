local EventGraphic = require("Source.Tower.EventGraphic")
local Motion = {}
local steps = {
    down = { 0, 1 },
    left = { -1, 0 },
    right = { 1, 0 },
    up = { 0, -1 },
    downLeft = { -1, 1 },
    downRight = { 1, 1 },
    upLeft = { -1, -1 },
    upRight = { 1, -1 }
}
local faces = { faceDown = 0, faceLeft = 1, faceRight = 2, faceUp = 3 }
local cardinal = { "down", "left", "right", "up" }

function Motion.Create(sequence, page, through)
    local commands = {}
    for token in sequence:gmatch("[^,]+") do
        local command = {}
        for part in token:gmatch("[^:]+") do
            command[#command + 1] = tonumber(part) or part
        end
        commands[#commands + 1] = command
    end
    return {
        commands = commands, index = 1, time = 0,
        page = page, through = through, skipBlocked = page and page.skip,
    }
end

-- XP sets event x/y when a step or jump starts. The sprite can still be in flight.
function Motion.LogicalPosition(actor)
    local route = actor.route or actor.patrol
    if route and route.from then return route.target end
    if actor.wave and actor.wave.step then
        for _, row in ipairs(actor.wave.step.rows) do
            if row.actor == actor then return row.to end
        end
    end
    return actor:getMapCell()
end

function Motion.Land(actor, position)
    local route = actor.route or actor.patrol
    if route and route.groundTranslation then
        actor:setTranslation(route.groundTranslation)
        route.groundTranslation = nil
    end
    actor:setMapPosition(sf.Vector2f.new(position.x, position.y))
    actor:getMap():updateActorOccupancy(actor)
end

local function jumpTiming(actor, route, dx, dy)
    -- XP jump_peak depends on distance and movement speed. Keep the map position on the ground.
    local distance = math.floor(math.sqrt(dx * dx + dy * dy) + 0.5)
    route.peak = 10 + distance - (route.speed or (actor.page and actor.page.speed) or 3)
    route.duration = 2 * route.peak / 40
    route.time = route.duration
    route.groundTranslation = actor:getTranslation()
end

function Motion.Travel(actor, destination, jump)
    if actor.wakeTowerTick then actor:wakeTowerTick() end
    local origin = Motion.LogicalPosition(actor)
    Motion.Land(actor, origin)
    local dx = assert(math.tointeger(destination.x - origin.x))
    local dy = assert(math.tointeger(destination.y - origin.y))
    if jump then
        actor.route = {
            commands = {}, index = 1, scriptJump = true,
            origin = origin, from = actor:getPosition(), target = destination,
            to = sf.Vector2f.new(destination.x * 32, destination.y * 32)
        }
        jumpTiming(actor, actor.route, dx, dy)
    else
        local sequence = string.rep(dx < 0 and "left," or "right,", math.abs(dx))
            .. string.rep(dy < 0 and "up," or "down,", math.abs(dy))
        actor.route = Motion.Create(sequence, nil, true)
    end
end

function Motion.StartPatrol(page)
    local route = Motion.Create(page.patrol, page)
    route.time = page.moveInterval or 0
    if page.patrolStartDelay then
        route.waitForControl = true
        route.time = page.patrolStartDelay
    end
    return route
end

local function direction(name, position, player)
    if name == "random" then
        return steps[cardinal[math.random(4)]]
    elseif name == "chase" or name == "flee" then
        local dx, dy = player.x - position.x, player.y - position.y
        local sign = name == "chase" and 1 or -1
        if math.abs(dx) > math.abs(dy) then
            return { dx > 0 and sign or -sign, 0 }
        end
        return { 0, dy > 0 and sign or -sign }
    end
    return steps[name]
end

function Motion.Update(actor, delta, contact)
    local route = actor.route or actor.patrol
    if not route or (not actor.route and actor.executing) then
        return
    end
    if route.waitForControl then
        if actor:getMap():getScene().towerMoveLock then
            return
        end
        route.waitForControl = false
    end
    route.time = route.time - delta
    if route.time > 0 then
        if route.from then
            local t = 1 - route.time / route.duration
            local x = route.from.x + (route.to.x - route.from.x) * t
            local y = route.from.y + (route.to.y - route.from.y) * t
            if route.groundTranslation then
                local ground = route.groundTranslation
                local height = 2 * route.peak * route.peak * t * (1 - t)
                actor:setTranslation(sf.Vector2f.new(ground.x, ground.y - math.floor(height)))
                actor:setPosition(sf.Vector2f.new(x, y))
            else
                actor:setPosition(sf.Vector2f.new(x, y))
            end
        end
        return
    end
    if route.from then
        Motion.Land(actor, route.target)
        route.from = nil
        if contact and actor.page and actor.page.trigger == "contact"
            and actor:getMapCell() == actor:getMap():getPlayer():getMapCell() then
            contact(actor)
            if actor.executing then return end
        elseif not contact and actor == actor:getMap():getPlayer() and not actor:getMap():getScene().towerOwner then
            actor:_dispatchArrival(actor:getMap(), actor:getPosition())
            if actor.route ~= route then return end
        end
        if route.page and (route.page.moveInterval or 0) > 0 then
            route.time = route.page.moveInterval
            return
        end
    end
    local cmd = route.commands[route.index]
    if not cmd then
        if actor.route then
            actor.route = nil
        elseif route.page.loop then
            route.index = 1
        else
            actor.patrol = nil
        end
        return
    end
    route.index = route.index + 1
    local name = cmd[1]
    local map = actor:getMap()
    local pos = actor:getMapCell()
    local player = map:getPlayer():getMapCell()
    local alternate
    if name == "wander" or name == "approach" then
        -- XP chooses an action out of six at each autonomous movement tick.
        local roll = math.random(6)
        if name == "wander" then
            if roll == 6 then
                route.time = route.page.moveInterval
                return
            end
            name = roll == 5 and route.page.forward or "random"
        elseif pos.x - player.x + pos.y - player.y >= 20 or roll == 5 then
            name = "random"
        elseif roll == 6 then
            name = route.page.forward
        else
            local dx, dy = player.x - pos.x, player.y - pos.y
            if dx == 0 and dy == 0 then return end
            local horizontal = dx ~= 0 and (dx > 0 and "right" or "left") or nil
            local vertical = dy ~= 0 and (dy > 0 and "down" or "up") or nil
            if math.abs(dx) > math.abs(dy) or (dx ~= 0 and math.abs(dx) == math.abs(dy) and math.random(2) == 1) then
                name, alternate = horizontal, vertical
            else
                name, alternate = vertical, horizontal
            end
        end
    end
    local step = direction(name, pos, player)
    if alternate and actor:getCollisionEnabled() and pos + sf.Vector2i.new(step[1],step[2]) ~= player
        and not map:isPassable(actor, pos + sf.Vector2i.new(step[1],step[2])) then
        step = steps[alternate]
    end
    if step or name == "jump" then
        local dx, dy = (step or {})[1] or cmd[2], (step or {})[2] or cmd[3]
        if actor.page and actor.page.turnOnMove and (dx == 0 or dy == 0) then
            local r = actor.page.rect
            local row = dx < 0 and 1 or dx > 0 and 2 or dy < 0 and 3 or 0
            actor.graphicRect = {r[1], row*r[4], r[3], r[4]}
        end
        local target = sf.Vector2i.new(math.floor(pos.x + dx), math.floor(pos.y + dy))
        local size = map:getSize()
        local outside = target.x < 0 or target.y < 0 or target.x >= size.x or target.y >= size.y
        if contact and name ~= "jump" and not route.through and actor:getCollisionEnabled()
            and target.x == player.x and target.y == player.y
            and actor.page and actor.page.trigger == "contact" then
            contact(actor)
        end
        if outside or (not route.through and actor:getCollisionEnabled() and not map:isPassable(actor, target)) then
            if not route.skipBlocked then
                route.index = route.index - 1
                route.time = 0.1
            end
            return
        end
        route.origin = pos
        route.from = actor:getPosition()
        route.target = target
        route.to = sf.Vector2f.new(route.from.x + dx * 32, route.from.y + dy * 32)
        if name == "jump" then
            jumpTiming(actor, route, dx, dy)
        else
            route.duration = 128 / (40 * 2 ^ (route.speed or (actor.page and actor.page.speed) or 3))
            route.time = route.duration
        end
    elseif name == "sound" then
        actor:playSound("/Game/Assets/Sounds/" .. cmd[2] .. ".wav", cmd[3], cmd[4] / 100)
    elseif name == "jumpPlayer" then
        Motion.Travel(actor, player, true)
    elseif name == "jumpAway" then
        actor:jumpRandom(cmd[2])
    elseif name == "speed" then
        route.speed = cmd[2]
    elseif name == "finalForm" then
        EventGraphic.Apply(actor, "/Game/Assets/Characters/Tower/nima.png", { 0, 48, 32, 48 }, 0, 0)
    elseif name == "pause" then
        route.time = cmd[2] / 20
    elseif name == "through" or name == "solid" then
        route.through = name == "through"
        -- XP commands 37/38 override the current page's initial through setting.
        actor:setCollisionEnabled(not route.through)
    elseif name == "opacity" then
        local graphic = actor.pageGraphic or actor
        graphic:setMaterialParameter("opacity", cmd[2] / 255)
    else
        local r = actor.page and actor.page.rect or { 0, 0, 32, 32 }
        local graphic = actor.pageGraphic or actor
        graphic:setTextureRect(sf.IntRect.new(r[1], math.floor(faces[name] * r[4]), r[3], r[4]))
        route.time = 0.025
    end
end

return Motion
