local Data = require("Global.Data")

local Wave = {}
local groups = setmetatable({}, { __mode = "k" })

-- These encounters have a single entrance. Reserve enemies are data only.
-- Keep the source square and reserve count with the save, not the scene.
local function reserveKey(scene)
    return "Wave_" .. scene:getGameInstance():getCurrentMapPath()
end

function Wave.Schedule(source, count, x, y)
    local scene = source:getMap():getScene()
    local origin = source:getMapPosition()
    scene:getGameInstance():setVariable(reserveKey(scene), {
        profile = source.profile, id = source.ID, count = count,
        x = x < 0 and origin.x or x, y = y < 0 and origin.y or y
    })
end

function Wave.Join(actor)
    local map = actor:getMap()
    local queue = groups[map] or {}
    groups[map] = queue
    actor.wave = queue
    actor.spawnOrder = tonumber(actor:getMapTag():match("^Spawn(%d+)$")) or 0
    local index = #queue + 1
    while index > 1 and queue[index - 1].spawnOrder > actor.spawnOrder do
        index = index - 1
    end
    table.insert(queue, index, actor)
end

function Wave.IsLeader(actor)
    return actor.wave[1] == actor and actor.wave.step == nil
end

local function admit(scene, map, reserve)
    local origin = sf.Vector2i.new(reserve.x, reserve.y)
    if not map:isPassable(scene:getPlayer(), origin) or origin == scene:getPlayer():getMapPosition() then
        return
    end
    local inst = scene:getGameInstance()
    local serial = (inst:getVariable("SpawnSerial") or 0) + 1
    local actor = assert(Data.GenActorFromClassPath("Data.Blueprints.Tower." .. reserve.profile,
        "Spawn" .. serial, { ID = reserve.id }))
    actor:setMapPosition(origin)
    map:spawnActor(actor, "default")
    scene:recordAddedActor(actor)
    inst:setVariable("SpawnSerial", serial)
    reserve.count = reserve.count - 1
    inst:setVariable(reserveKey(scene), reserve)
end

local function nextStep(map, actor, pos, goal)
    local dx, dy = goal.x - pos.x, goal.y - pos.y
    if dx == 0 or dy == 0 then
        local step = sf.Vector2i.new(dx == 0 and 0 or dx > 0 and 1 or -1, dy == 0 and 0 or dy > 0 and 1 or -1)
        if map:isPassable(actor, pos + step) then
            return step
        end
    end
    return map:findPath(pos, goal, actor)[1]
end

-- One clock advances the entire line. Independent move timers can finish
-- one frame apart and leave two enemies occupying the same cell.
local function advance(queue, map, player, contact)
    local first = queue[1]
    local origin = first:getMapPosition()
    if math.abs(player.x - origin.x) + math.abs(player.y - origin.y) <= 1 then
        contact(first)
        return
    end
    local step = nextStep(map, first, origin, player)
    if not step then
        return
    end
    local destination = sf.Vector2i.new(math.floor(origin.x + step.x), math.floor(origin.y + step.y))
    local rows = {}
    for _, actor in ipairs(queue) do
        local pos = actor:getMapPosition()
        if math.abs(destination.x - pos.x) + math.abs(destination.y - pos.y) ~= 1 then
            break
        end
        rows[#rows + 1] = { actor = actor, from = pos, to = destination }
        destination = pos
    end
    queue.step = { rows = rows, elapsed = 0.0, duration = 32 / first.speed }
end

local function moveLine(scene, queue, delta)
    local step = queue.step
    step.elapsed = step.elapsed + delta
    local t = math.min(step.elapsed / step.duration, 1.0)
    -- At exactly half a tile the engine rounds ties to even. All members
    -- must change cell on the same side of that boundary.
    if math.abs(t - 0.5) < 0.0001 then
        t = 0.5001
    end
    for _, row in ipairs(step.rows) do
        if t == 1 then
            row.actor:setMapPosition(row.to)
            scene:getGameMap():updateActorOccupancy(row.actor)
            scene:recordActorPosition(row.actor, row.to)
        else
            local x = row.from.x + (row.to.x - row.from.x) * t
            local y = row.from.y + (row.to.y - row.from.y) * t
            row.actor:setPosition(sf.Vector2f.new(x * 32, y * 32))
        end
    end
    if t == 1 then
        queue.step = nil
    end
end

function Wave.Update(scene, delta, contact)
    local map = scene:getGameMap()
    local inst = scene:getGameInstance()
    local reserve = inst:getVariable(reserveKey(scene))
    local queue = groups[map]
    if not queue and not reserve then
        return
    end
    if scene.towerOwner or scene.towerDefeat or scene:isDialogueBlocking() or scene._windows:isBlocking() then
        return
    end
    queue = queue or {}
    if queue.step then
        moveLine(scene, queue, delta)
        return
    end
    for i = #queue, 1, -1 do
        local actor = assert(queue[i])
        ---@cast actor Source.MapActors.TowerEnemy
        if actor:isDestroyed() or not actor.page or not actor.page.charge then
            table.remove(queue, i)
        elseif actor.executing or actor:isMoving() or actor.route then
            return
        end
    end
    if reserve and reserve.count > 0 then
        admit(scene, map, reserve)
        queue = groups[map] or queue
    end
    if #queue == 0 then
        groups[map] = nil
        if reserve and reserve.count == 0 then
            inst:setVariable(reserveKey(scene), nil)
        end
        return
    end
    advance(queue, map, scene:getPlayer():getMapPosition(), contact)
end

return Wave
