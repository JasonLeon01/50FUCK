local Data = require("Global.Data")
local Motion = require("Source.Tower.Motion")

local Wave = {}
---@class Source.Tower.WaveQueue: Source.MapActors.TowerEnemy[]
---@field waiting Source.MapActors.TowerEnemy[]
---@field step table?
---@type table<GameMap, Source.Tower.WaveQueue>
local groups = setmetatable({}, { __mode = "k" })

-- These encounters have a single entrance. Reserve enemies are data only.
-- Keep the source square and reserve count with the save, not the scene.
local function reserveKey(scene)
    return "Wave_" .. scene:getGameInstance():getCurrentMapPath()
end

function Wave.Schedule(source, count, x, y)
    local scene = source:getMap():getScene()
    local origin = source:getMapCell()
    scene:getGameInstance():setVariable(reserveKey(scene), {
        profile = source.profile, id = source.ID, count = count,
        x = x < 0 and origin.x or x, y = y < 0 and origin.y or y
    })
end

local function queueFor(map)
    local queue = groups[map]
    if not queue then
        queue = { waiting = {} }
        groups[map] = queue
    end
    return queue
end

function Wave.Join(actor)
    local map = actor:getMap()
    local queue = queueFor(map)
    actor.wave = queue
    actor.spawnOrder = tonumber(actor:getMapTag():match("^Spawn(%d+)$")) or 0
    -- A reload rebuilds live copies at their original entrance. Admit them
    -- one at a time, just like copies still in the reserve.
    for _, active in ipairs(queue) do
        if active:getMapCell() == actor:getMapCell() then
            actor:setVisible(false, false)
            actor:setCollisionEnabled(false)
            table.insert(queue.waiting, actor)
            table.sort(queue.waiting, function (a, b) return a.spawnOrder < b.spawnOrder end)
            return
        end
    end
    local index = #queue + 1
    while index > 1 and queue[index - 1].spawnOrder > actor.spawnOrder do
        index = index - 1
    end
    table.insert(queue, index, actor)
end

function Wave.IsLeader(actor)
    return actor.wave[1] == actor and actor.wave.step == nil
end

function Wave.DiscardCopy(actor)
    local inst = actor:getMap():getScene():getGameInstance()
    local path = inst:getCurrentMapPath()
    local tag = actor:getMapTag()
    local records = inst:getAddedActors(path)
    for i, record in ipairs(records) do
        if record.tag == tag then
            table.remove(records, i)
            break
        end
    end
    inst:getActorPositions(path)[tag] = nil
    inst:setVariable(actor.localPrefix .. "A", nil)
    inst:setVariable(actor.localPrefix .. "B", nil)
    actor:destroy()
end

local function admit(scene, map, reserve)
    local origin = sf.Vector2i.new(reserve.x, reserve.y)
    if not map:isPassable(scene:getPlayer(), origin) or origin == scene:getPlayer():getMapCell() then
        return
    end
    local inst = scene:getGameInstance()
    local serial = (inst:getVariable("SpawnSerial") or 0) + 1
    local actor = assert(Data.GenActorFromClassPath("Data.Blueprints.Tower." .. reserve.profile,
        "Spawn" .. serial, { ID = reserve.id }))
    actor:setMapPosition(sf.Vector2f.new(origin.x, origin.y))
    local layers = map:getTilemap():getLayerNameList()
    map:spawnActor(actor, layers[#layers])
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
    local origin = first:getMapCell()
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
        local pos = actor:getMapCell()
        if math.abs(destination.x - pos.x) + math.abs(destination.y - pos.y) ~= 1 then
            break
        end
        rows[#rows + 1] = { actor = actor, from = pos, to = destination }
        destination = pos
    end
    queue.step = { rows = rows, elapsed = 0.0, duration = 32 / first.speed }
end

local function moveLine(queue, delta)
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
            Motion.Land(row.actor, row.to)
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
    queue = queue or queueFor(map)
    if queue.step then
        moveLine(queue, delta)
        return
    end
    for i = #queue, 1, -1 do
        local actor = queue[i]
        if actor:isDestroyed() or not actor.page or not actor.page.charge then
            table.remove(queue, i)
        elseif actor.executing or actor:isMoving() or actor.route then
            return
        end
    end
    if #queue.waiting > 0 then
        local actor = queue.waiting[1]
        if actor:isDestroyed() or not actor.page or not actor.page.charge then
            table.remove(queue.waiting, 1)
        elseif map:isPassable(scene:getPlayer(), actor:getMapCell())
            and actor:getMapCell() ~= scene:getPlayer():getMapCell() then
            table.remove(queue.waiting, 1)
            actor:setVisible(true, false)
            actor:setCollisionEnabled(actor.page.solid)
            table.insert(queue, actor)
        end
    elseif reserve and reserve.count > 0 then
        admit(scene, map, reserve)
    end
    if #queue == 0 then
        if #queue.waiting > 0 then return end
        groups[map] = nil
        if reserve and reserve.count == 0 then
            inst:setVariable(reserveKey(scene), nil)
        end
        return
    end
    advance(queue, map, scene:getPlayer():getMapCell(), contact)
end

return Wave
