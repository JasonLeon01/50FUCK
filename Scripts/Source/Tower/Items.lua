local GlobalCore = require("GlobalCore")
local Engine = require("Engine")
local Items = {}

local function removeTiles(scene, map, layer, cells)
    local changed = map:setTerrainTiles(layer, cells, nil)
    scene:recordTerrainDestructions(layer, changed)
    return #changed > 0
end

local function removeEvent(scene, actor)
    actor:setLocal("A", true)
    actor:eraseUntilExit()
    scene:recordDestroyedActor(actor)
end

local function breakWalls(player, wholeFloor)
    local map = player:getMap()
    local scene = map:getScene()
    local pos = player:getMapCell()
    local function affected(cell)
        return wholeFloor or math.abs(pos.x - cell.x) + math.abs(pos.y - cell.y) == 1
    end
    local tiles, uncovered = {}, {}
    for y = 0, 14 do
        for x = 0, 19 do
            local cell = sf.Vector2i.new(x, y)
            if affected(cell) then
                local tile = map:getTerrainTile("default", cell)
                if tile ~= nil and (wholeFloor or tile == 5 or tile == 6 or tile == 7) then
                    tiles[#tiles + 1] = cell
                    if tile == 298 and map:getTilemap():getLayer("barrier") then uncovered[#uncovered + 1] = cell end
                end
            end
        end
    end
    local used = removeTiles(scene, map, "default", tiles)
    if #uncovered > 0 then
        scene:recordTerrainDestructions("barrier", map:setTerrainTiles("barrier", uncovered, 6))
    end
    for _, actor in ipairs(map:getAllActors()) do
        if actor.localPrefix and actor.page and affected(actor:getMapCell()) then
            local name = scene:getGameInstance():getVariable(actor.localPrefix .. "EventName")
            if name == "暗墙" or name == nil and actor.page.breakable then
                removeEvent(scene, actor)
                used = true
            end
        end
    end
    if wholeFloor or used then player:removeItem(wholeFloor and "ClearWall" or "BreakWall", 1) end
end

function Items.Use(player, id)
    local map = player:getMap()
    if id == "ClearWall" or id == "BreakWall" then
        breakWalls(player, id == "ClearWall")
    elseif id == "Bomb" then
        local Actions = require("Source.Tower.Actions")
        Actions.playEffect(player, -1, 6)
        map:getScene():getGameInstance():setVariable("V19", 1)
        map:getScene().towerDefeat = true
    elseif id == "YellowMaster" then
        local scene = map:getScene()
        GlobalCore.AudioManager.playSound("/Game/Assets/Sounds/door.wav", Engine.SoundFilter.new({ volume = 80 }))
        for _, actor in ipairs(map:getAllActors()) do
            if actor.page and actor.localPrefix then
                local key = scene:getGameInstance():getVariable(actor.localPrefix .. "GateKey")
                local pos = actor:getMapCell()
                if (key == "KEY_Y" or key == nil and actor.page.yellowDoor)
                    and pos.x >= 6 and pos.x <= 18 and pos.y >= 1 and pos.y <= 13 then
                    removeEvent(scene, actor)
                end
            end
        end
        player:removeItem(id, 1)
    elseif id == "BreakLava" then
        local pos, cells = player:getMapCell(), {}
        for _, offset in ipairs({{0,-1},{0,1},{-1,0},{1,0}}) do
            local cell = sf.Vector2i.new(pos.x + offset[1], pos.y + offset[2])
            if map:getTerrainTile("upper", cell) == 14 then cells[#cells + 1] = cell end
        end
        removeTiles(map:getScene(), map, "upper", cells)
    else
        return false
    end
    return true
end

return Items
