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

function Motion.Create(sequence, page)
    local commands = {}
    for token in sequence:gmatch("[^,]+") do
        local name, a, b = token:match("^(%a+):?([%-0-9]*):?([%-0-9]*)$")
        commands[#commands + 1] = { name, tonumber(a), tonumber(b) }
    end
    return { commands = commands, index = 1, time = 0, page = page }
end

-- Only a completed tile is a save point. A jump's interpolated screen
-- coordinates may correspond to a different, impassable tile.
function Motion.Land(actor, position)
    actor:setMapPosition(position)
    local map = actor:getMap()
    map:updateActorOccupancy(actor)
    if actor.profile then
        map:getScene():recordActorPosition(actor, position)
    end
end

function Motion.ResumePatrol(actor, page, instance)
    local route = Motion.Create(page.patrol, page)
    local state = instance:getVariable(actor.localPrefix .. "Patrol")
    if state and state.page == actor.pageIndex then
        route.index = state.nextCommand
    elseif page.patrolStartDelay then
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
            actor:setPosition(sf.Vector2f.new(x, y - (route.jump and 64 * t * (1 - t) or 0)))
        end
        return
    end
    if route.from then
        Motion.Land(actor, route.target)
        if route.page then
            local instance = actor:getMap():getScene():getGameInstance()
            instance:setVariable(actor.localPrefix .. "Patrol", {
                page = actor.pageIndex, nextCommand = route.index
            })
        end
        route.from = nil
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
    local pos = actor:getMapPosition()
    local player = map:getPlayer():getMapPosition()
    local step = direction(name, pos, player)
    if step or name == "jump" then
        local dx, dy = (step or {})[1] or cmd[2], (step or {})[2] or cmd[3]
        local target = sf.Vector2i.new(math.floor(pos.x + dx), math.floor(pos.y + dy))
        local size = map:getSize()
        if target.x < 0 or target.y < 0 or target.x >= size.x or target.y >= size.y then
            route.time = 0.15
            return
        end
        if contact and not route.through
            and target.x == player.x and target.y == player.y
            and actor.page.trigger == "contact" then
            contact(actor)
        end
        if not route.through and actor:getCollisionEnabled() and not map:isPassable(actor, target) then
            if not route.page or not route.page.skip then
                route.index = route.index - 1
            end
            route.time = 0.1
            return
        end
        route.origin = pos
        route.from = actor:getPosition()
        route.target = target
        route.jump = name == "jump"
        route.to = sf.Vector2f.new(route.from.x + dx * 32, route.from.y + dy * 32)
        route.duration = route.jump and 0.45 or 128 / (40 * 2 ^ (route.page and route.page.speed or 3))
        route.time = route.duration
    elseif name == "pause" then
        route.time = cmd[2] / 20
    elseif name == "through" or name == "solid" then
        route.through = name == "through"
        actor:setCollisionEnabled(not route.through and (not actor.page or actor.page.solid))
    elseif name == "opacity" then
        actor:setMaterialParameter("opacity", cmd[2] / 255)
    else
        local r = actor.page and actor.page.rect or { 0, 0, 32, 32 }
        actor:setTextureRect(sf.IntRect.new(r[1], math.floor(faces[name] * r[4]), r[3], r[4]))
        route.time = 0.025
    end
end

return Motion
