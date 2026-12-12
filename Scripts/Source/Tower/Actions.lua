local Engine = require("Engine")
local GlobalCore = require("GlobalCore")
local BattleResultCode = require("Enums.BattleResultCode")
local Motion = require("Source.Tower.Motion")
local MapPath = require("Global.Utils.MapPath")
local UnplacedEvents = require("Source.Configs.TowerUnplacedEvents")
local MotaBattleAbility = require("Source.Gameplay.MotaBattleAbility")
local Constants = require("Source.Configs.GameplayConstants")
local Audio = GlobalCore.AudioManager
---@class (partial) Source.Tower.Actions
local Actions = {}

---@return Source.Scenes.SceneMap.SceneMap
local function sceneOf(actor)
    return actor:getMap():getScene()
end

local function isTowerActor(actor)
    local TowerEvent = require("Source.MapActors.TowerEvent")
    local TowerEnemy = require("Source.MapActors.TowerEnemy")

    return Class.isInstance(actor, TowerEvent) or Class.isInstance(actor, TowerEnemy)
end

local function instance(actor)
    return sceneOf(actor):getGameInstance()
end

local function target(actor, event)
    if event == 0 then
        return actor
    elseif event == -1 then
        return actor:getMap():getPlayer()
    end
    return assert(actor:getMap():getActorByTag(string.format("E%02d", event)))
end

local function finished()
    local operation = Engine.AsyncOperation.new()
    operation:complete(true)
    return operation
end

function Actions:startCountdown()
    local scene = sceneOf(self)
    scene.towerCountdown = 15
    self.erased = true
end

function Actions:setFlag(name, value)
    local inst = instance(self)
    inst:setVariable(name, value)
    if name == "S126" or name == "V211" then
        inst:setVariable("DanceStairsHidden", inst:getVariable("S126") == 1 and inst:getVariable("V211") < 4 and 1 or 0)
    end
end

function Actions:addFlag(name, delta)
    self:setFlag(name, instance(self):getVariable(name) + delta)
end

function Actions:setLocal(key, enabled)
    self:setFlag(self.localPrefix .. key, enabled and 1 or 0)
end

function Actions:testRequirement(test, amount)
    local player = sceneOf(self):getPlayer()
    if test == "A" then
        return (instance(self):getVariable(self.localPrefix .. "A") or 0) == amount
    end
    if test:match("^S%d+$") then
        return instance(self):getVariable(test) == amount
    elseif test == "FacingLeft" then
        return player.direction == Engine.Direction.LEFT
    elseif test == "V136" then
        return instance(self):getVariable(test) >= amount
    elseif test == "MerchantPrice" then
        return instance(self):getVariable("V136") >= instance(self):getVariable("V172")
    end
    local variable, comparison = test:match("^(V%d+)([<>=]+)$")
    if variable then
        local value = instance(self):getVariable(variable)
        return comparison == "=" and value == amount or comparison == ">=" and value >= amount
            or comparison == "<" and value < amount
    end
    local choices = test:match("^V176in([%d,]+)$")
    if choices then
        return ("," .. choices .. ","):find("," .. instance(self):getVariable("V176") .. ",", 1, true) ~= nil
    elseif test == "HPAbove" then
        return player.attributes.HP > amount
    elseif test == "FacingDown" then
        return player.direction == Engine.Direction.DOWN
    elseif test == "FacingRight" then
        return player.direction == Engine.Direction.RIGHT
    elseif test == "Backstep" then
        return self:tryBackstep(amount)
    end
    if test == "GOLD" then
        return player.attributes.GOLD >= amount
    end
    return player:getItemCount(test) >= amount
end

function Actions:changeStat(stat, delta)
    local player = sceneOf(self):getPlayer()
    player:setAttr(stat, math.max(0, player:getAttr(stat, true) + delta))
    if stat == "HP" and delta < 0 then
        self:getMap():addDamageText(tostring(-delta), player:getPosition(), player)
    end
end

function Actions:collectStat(stat, amount)
    self:playSound("/Game/Assets/Sounds/item.wav", 80)
    self:changeStat(stat, amount)
    self:setLocal("A", true)
end

function Actions:collectScaledStat(stat, amount)
    self:collectStat(stat, amount * instance(self):getVariable("V136"))
end

function Actions:giveItem(item, count)
    local player = sceneOf(self):getPlayer()
    if count < 0 then
        player:removeItem(item, math.min(-count, player:getItemCount(item)))
    elseif count > 0 then
        player:addItem(item, count)
    end
end

function Actions:collectItem(item)
    local inst = instance(self)
    self:playSound("/Game/Assets/Sounds/item.wav", 80)
    self:giveItem(item, 1)
    self:setLocal("A", true)
    local key = "Found_" .. item
    if not inst:getVariable(key) then
        inst:setVariable(key, true)
        local Data = require("Source.Data")
        local data = Data.GetGeneralItemData(item)
        ---@cast self Source.MapActors.TowerEvent
        return sceneOf(self):showMessage(data.name, data.desc, self)
    end
    return finished()
end

function Actions:weaken(percent)
    local player = sceneOf(self):getPlayer()
    for _, key in ipairs({ "ATK", "DEF" }) do
        player:setAttr(key, math.floor(player:getAttr(key, true) * percent / 100))
    end
end

---@diagnostic disable-next-line: unused, Blueprint receiver
function Actions:playSound(file, volume, pitch)
    Audio.playSound(file, Engine.SoundFilter.new({ volume = volume, pitch = pitch or 1.0 }))
end

---@diagnostic disable-next-line: unused, Blueprint receiver
function Actions:stopSound()
    Audio.stopSound()
end

function Actions:playMusic(file, volume, pitch)
    sceneOf(self):playBgm(file, Engine.MusicFilter.new({ volume = volume, pitch = pitch }))
end

function Actions:transfer(map, x, y)
    sceneOf(self).towerTransfer = { map, x, y, instance(self):getVariable("V2") == 2 and y == 9 and x == 10 }
end

function Actions:placeActor(event, x, y)
    local actor = target(self, event)
    for _, route in pairs({ forced = actor.route, patrol = actor.patrol }) do
        route.from = nil
        route.time = 0
    end
    Motion.Land(actor, sf.Vector2i.new(x, y))
end

function Actions:startRoute(event, route, skipBlocked)
    local actor = target(self, event)
    actor.route = Motion.Create(route)
    actor.route.skipBlocked = skipBlocked
    self.movingActors = self.movingActors or {}
    self.movingActors[actor] = true
end

function Actions:walkToStair(event, stair, rowOnly)
    local actor = target(self, event)
    local destination = target(self, stair):getMapCell()
    local x = rowOnly and actor:getMapCell().x or destination.x
    -- XP disables through on the approach and enables it for the final exit.
    actor:setCollisionEnabled(rowOnly)
    local operation = actor:setRouteTo(sf.Vector2f.new(x, destination.y))
    return operation
end

function Actions:walkThroughTo(event, x, y)
    local actor = target(self, event)
    actor.speed = 10 * 2 ^ (actor.page and actor.page.speed or 3)
    actor:setCollisionEnabled(false)
    local operation = actor:setRouteTo(sf.Vector2i.new(x, y), true)
    return operation
end

function Actions:waitForRoutes()
    local actors = self.movingActors or {}
    self.movingActors = nil
    return Engine.AsyncOperation.new(function (op)
        for actor in pairs(actors) do
            if actor.route and not actor:isDestroyed() then
                return
            end
        end
        op:complete(true)
    end)
end

function Actions:rememberPositions()
    local inst = instance(self)
    local event = math.tointeger(inst:getVariable("V117") or 0)
    local actor = target(self, assert(event))
    local pos = Motion.LogicalPosition(actor)
    if pos.x ~= 0 and pos.y ~= 0 then
        sceneOf(self):recordActorPosition(actor, pos)
    else
        -- Game_Event ignores either zero coordinate when rebuilding the map.
        inst:getActorPositions(assert(inst:getCurrentMapPath()))[actor:getMapTag()] = nil
    end
    inst:setVariable("V117", 0)
end

function Actions:openGate(key)
    key = instance(self):getVariable(self.localPrefix .. "GateKey") or key
    self:playSound("/Game/Assets/Sounds/door.wav", 80)
    if key ~= "" and not sceneOf(self):getPlayer():removeItem(key, 1) then
        return finished()
    end
    local frames = assert(self.page).quickOpen and "faceLeft,faceRight,faceUp"
        or "faceLeft,faceLeft,faceLeft,faceRight,faceRight,faceRight,faceUp,faceUp,faceUp"
    self:startRoute(0, frames)
    return Engine.AsyncOperation.new(function (op)
        if not self.route then
            self:setLocal("A", true)
            op:complete(true)
        end
    end)
end

function Actions:fight()
    ---@cast self Source.MapActors.TowerEnemy
    local specials = self.attributes.special
    if specials.Backstep and self:tryBackstep(specials.Backstep) then return finished() end
    if specials.Multiply then self:copyAround(0, specials.Multiply) end
    local player = sceneOf(self):getPlayer()
    local event = GlobalCore.GameplayEventData.new(player, player, Constants.COMBAT_BATTLE_EVENT, { commit = false })
    local result = assert(self:getAbilitySystemComponent():tryActivateAbility(MotaBattleAbility.id, event))
    local scene = sceneOf(self)
    local attack = player:playAttackAnimationAt(scene, self:getPosition())
    scene:getGameMap():addDamageText(tostring(result.data.damage), player:getPosition(), player)
    if result.code ~= BattleResultCode.WIN then
        player:setAttr("HP", 0)
        self:defeat()
        return Engine.AsyncOperation.new()
    end
    local gold = self.attributes.GOLD
    if player:hasItem("UnluckyCoin") then
        gold = gold // 2
    end
    local duration = attack and attack:getVisualDuration() or 0.15
    return scene:addTimer(duration, function ()
        -- Save restoration must never see the payout while the enemy is still alive.
        MotaBattleAbility.CommitResult(result)
        player:addAttr("GOLD", gold)
        self:setLocal("A", true)
    end, false)
end

function Actions:repeatEvent()
    ---@cast self Source.MapActors.TowerEnemy
    local scene = sceneOf(self)
    local running = false
    return Engine.AsyncOperation.new(function (op)
        if self:isDestroyed() or self:getMap() ~= scene:getGameMap() or scene.towerDefeat then
            op:cancel()
        elseif not running then
            running = true
            Engine.Actor.BlueprintEvent(self, Engine.Actor, "onRepeat", {}, function () running = false end)
        end
    end)
end

function Actions:playEffect(event, animation)
    local actor = target(self, event)
    local Data = require("Global.Data")

    local key = animation == 1 and "attack" or string.format("Tower%02d", animation)
    local data = Data.GetAnimation(key)
    require("Source.Tower.EventGraphic").StartFlashes(actor, data.timeTags or {})
    local clip = GlobalCore.Animation.new(data, true)
    local pos = actor:getPosition()
    local offset = animation == 7 and 0 or (animation == 11 or animation == 3 or animation == 20) and 32 or 16
    clip:setPosition(animation == 9 and sf.Vector2f.new(384, 240) or sf.Vector2f.new(pos.x + 16, pos.y + offset))
    sceneOf(self):addAnim(clip)
end

function Actions:lightning(lethal)
    self:playSound("/Game/Assets/Sounds/Pikaqiu！.wav", 80)
    local scene = sceneOf(self)
    local op = Engine.AsyncOperation.new()
    local amounts = { 11, 45, 1, 4 }
    local function strike(i)
        if i == 1 then
            self:playEffect(-1, 7)
        end
        self:changeStat("HP", lethal and -23333333 or -amounts[i])
        if i < 4 then
            scene:addTimer(0.25, function () strike(i + 1) end)
        elseif scene:getPlayer().attributes.HP <= 0 then
            scene:addTimer(1, function () self:defeat() end)
        else
            op:complete(true)
        end
    end
    scene:addTimer(1.75, function () strike(1) end)
    return op
end

function Actions:explode(radius, animation)
    local map = self:getMap()
    local pos = self:getMapCell()
    local function near(other)
        return math.abs(other.x - pos.x) <= radius and math.abs(other.y - pos.y) <= radius
    end
    for _, actor in ipairs(map:getAllActors()) do
        if isTowerActor(actor) and near(actor:getMapCell()) then
            ---@cast actor Source.MapActors.TowerEvent
            actor:setLocal("A", true)
        end
    end
    local positions = {}
    for x = math.max(0, pos.x - radius), math.min(19, pos.x + radius) do
        for y = math.max(0, pos.y - radius), math.min(14, pos.y + radius) do
            positions[#positions + 1] = sf.Vector2i.new(x, y)
        end
    end
    for _, layer in ipairs({ "default", "upper" }) do
        map:setTerrainTiles(layer, positions, nil)
    end
    local hit = near(sceneOf(self):getPlayer():getMapCell())
    self:playEffect(hit and -1 or 0, animation)
    if hit then
        self:defeat()
    end
end

function Actions:checkDefeat()
    if sceneOf(self):getPlayer().attributes.HP <= 0 then
        self:defeat()
    end
end

function Actions:defeat()
    sceneOf(self).towerDefeat = true
end

function Actions:spawnCopies(event, count, x, y)
    local Data = require("Global.Data")
    local source = target(self, event)
    if source.ID and count > 1 then
        local Wave = require("Source.Tower.Wave")
        Wave.Schedule(source, count, x, y)
        return
    end
    local scene = sceneOf(self)
    local map = self:getMap()
    local inst = instance(self)
    for _ = 1, count do
        local serial = (inst:getVariable("SpawnSerial") or 0) + 1
        inst:setVariable("SpawnSerial", serial)
        local actor = assert(Data.GenActorFromClassPath(
                "Data.Blueprints.Tower." .. source.profile, nil,
                source.ID
                    and {
                        ID = source.ID
                    } or nil
            ))
        actor:setMapTag("Spawn" .. serial)
        actor:setMapPosition(x < 0 and source:getMapPosition() or sf.Vector2f.new(x, y))
        map:spawnActor(actor, assert(map:getActorLayer(source)))
        scene:recordAddedActor(actor)
        if count == 1 then return actor end
    end
end

function Actions:fillWithKeys(event)
    local map = self:getMap()
    for x = 7, 17 do
        for y = 2, 12 do
            local pos = sf.Vector2i.new(x, y)
            if map:isPassable(sceneOf(self):getPlayer(), pos)
                and #map:getOverlapsAt(x, y, sceneOf(self):getPlayer()) == 0 then
                self:spawnCopies(event, 1, x, y)
            end
        end
    end
end

function Actions:setGroupActive(first, last, active)
    for i = first, last do
        target(self, i):setLocal("A", not active)
    end
end

function Actions:changeMonster(event, id)
    local actor = target(self, event)
    local Data = require("Source.Data")
    local data = Data.GetGeneralEnemyData(id)
    instance(self):setVariable(actor.localPrefix .. "Monster", id)
    instance(self):setVariable(actor.localPrefix .. "EventName", id)
    actor.ID = id
    actor.attributes.name = data.name
    actor:replaceSpecials(data.special)
    for _, key in ipairs({ "MAXHP", "ATK", "DEF", "GOLD", "EXP" }) do
        actor:setAttr(key, data[key])
    end
    actor:applyCaptainStats()
end

function Actions:applyCaptainStats()
    ---@cast self Source.MapActors.TowerEnemy
    local count = instance(self):getVariable("V220") or 0
    if self.ID == "EarthCaptain" then
        self:setAttr("MAXHP", 150 + 150 * count)
        self:setAttr("ATK", 120 + 5 * count)
        self:setAttr("DEF", 50 + 5 * count)
    elseif self.ID == "WallCaptain" then
        self:setAttr("ATK", instance(self):getVariable("S142") == 1 and 290 or 250)
    elseif self.ID == "HorseCaptain" then
        self:setAttr("MAXHP", 150 + 5 * count)
        self:setAttr("ATK", 190 + 5 * count)
        self:setAttr("DEF", 50)
    end
end

function Actions:refreshCaptains()
    for _, actor in ipairs(self:getMap():getAllActors()) do
        if Class.isInstance(actor, require("Source.MapActors.TowerEnemy")) then
            ---@cast actor Source.MapActors.TowerEnemy
            actor:applyCaptainStats()
        end
    end
    self:refreshDamage()
end

function Actions:setCaptainPitch()
    self.captainPitch = math.ceil(100 + 50 * (12 - instance(self):getVariable("V221")) / 12) / 100
end

function Actions:playCaptainVoice(file)
    self:playSound(file, 100, self.captainPitch)
end

function Actions:setEventName(event, name)
    local actor = target(self, event)
    local inst = instance(self)
    inst:setVariable(actor.localPrefix .. "EventName", name)
    local keys = { ["黄门"] = "KEY_Y", ["蓝门"] = "KEY_B", ["红门"] = "KEY_R" }
    actor:setGateKey(keys[name] or "")
end

function Actions:setEventSwitch(event, key, value)
    target(self, event):setLocal(key, value)
end

function Actions:setGateKey(key)
    instance(self):setVariable(self.localPrefix .. "GateKey", key)
end

function Actions:multiplyFlag(key, factor)
    self:setFlag(key, instance(self):getVariable(key) * factor)
end

function Actions:readGold(key)
    self:setFlag(key, sceneOf(self):getPlayer().attributes.GOLD)
end

function Actions:payFromVariable(key)
    self:changeStat("GOLD", -instance(self):getVariable(key))
end

function Actions:readHighestFloor(key)
    local highest = assert(math.tointeger(instance(self):getVariable("V2")))
    for _, path in ipairs(instance(self):getVisitedMapPaths()) do
        highest = math.max(highest, math.tointeger(path:match("Floor(%d+)")) or 0)
    end
    self:setFlag(key, highest)
end

function Actions:visitShop(rank)
    self:setFlag("V196", math.max(assert(math.tointeger(instance(self):getVariable("V196"))), rank))
end

function Actions:nuclearDamage()
    self:changeStat("HP", -1145141919810)
end

function Actions:smashDamage()
    self:changeStat("HP", -100101101110)
end

function Actions:raiseSilverAttack()
    self:addFlag("SilverAttackBonus", 5)
    ---@cast self Source.MapActors.TowerEnemy
    self:setAttr("ATK", self:getAttr("ATK") + 5)
end

local function terrainPassable(map, pos)
    -- Game_Map.passable? checks tile events before the three terrain layers.
    for _, actor in ipairs(map:getOverlapsAt(pos.x, pos.y, map:getPlayer())) do
        if actor.page and actor.page.terrainPassable ~= nil and actor:getMapCell() == pos then
            return actor.page.terrainPassable
        end
    end
    local tilemap = map:getTilemap()
    local layers = tilemap:getLayerNameList()
    for i = #layers, 1, -1 do
        local layer = tilemap:getLayer(layers[i])
        if layer:getVisible() and layer:hasContent(pos) then
            for direction = 0, 3 do
                if layer:isDirectionPassable(pos, direction) then return true end
            end
            return false
        end
    end
    return true
end

function Actions:tryBackstep(damage)
    local player = sceneOf(self):getPlayer()
    local pos = player:getMapCell()
    local distance = self:getMapCell() == pos and 2 or 1
    local direction = player.direction
    local x = pos.x + (direction == Engine.Direction.LEFT and distance or direction == Engine.Direction.RIGHT and -distance or 0)
    local y = pos.y + (direction == Engine.Direction.UP and distance or direction == Engine.Direction.DOWN and -distance or 0)
    local destination = sf.Vector2i.new(math.floor(x), math.floor(y))
    if x < 6 or x > 18 or y < 1 or y > 13 or not terrainPassable(self:getMap(), destination) then return false end
    self:placeActor(0, x, y)
    if damage == 0 or instance(self):getVariable("S57") ~= 1 then
        self:playEffect(0, 20)
        if damage > 0 then
            self:changeStat("HP", -damage)
            self:checkDefeat()
        end
    end
    return true
end

local function copyCells(self, event, x1, y1, x2, y2, walls, spent)
    local map = self:getMap()
    local inst = instance(self)
    local path = assert(inst:getCurrentMapPath())
    local occupied = {}
    local function mark(tag, x, y)
        local removed = inst:getVariable(path .. "_" .. tag .. "_A") == 1
        if removed == walls then occupied[y * 20 + x] = true end
    end
    for tag, cell in pairs(UnplacedEvents[MapPath.BasenameWithoutExtension(path)] or {}) do
        mark(tag, cell[1], cell[2])
    end
    for _, other in ipairs(map:getAllActors()) do
        local tag = other:getMapTag()
        if other.localPrefix or tag:match("^E%d+$") then
            local p = Motion.LogicalPosition(other)
            mark(tag, p.x, p.y)
        end
    end
    for x = x1, x2 do
        for y = y1, y2 do
            local pos = sf.Vector2i.new(x, y)
            if not occupied[y * 20 + x] and terrainPassable(map, pos) ~= walls then
                local clone = self:spawnCopies(event, 1, x, y)
                -- Copies of the multiplying sword still give ATK, once per copy.
                if clone and spent then clone:setLocal("E", true) end
            end
        end
    end
end

local trialKeys = { "KEY_Y", "KEY_B", "KEY_R" }

function Actions:startKeyTrial()
    local player = sceneOf(self):getPlayer()
    local counts = {}
    for i, key in ipairs(trialKeys) do
        counts[i] = player:getItemCount(key)
        self:giveItem(key, -counts[i])
        self:giveItem(key, 9)
    end
    self:setFlag("V213", counts)
end

function Actions:restoreTrialKeys()
    local counts = instance(self):getVariable("V213")
    if type(counts) == "table" then
        for i, key in ipairs(trialKeys) do
            self:giveItem(key, -sceneOf(self):getPlayer():getItemCount(key))
            self:giveItem(key, counts[i])
        end
    end
end

function Actions:saveTrialHP()
    self:setFlag("V215", sceneOf(self):getPlayer().attributes.HP)
end

function Actions:restoreTrialHP()
    sceneOf(self):getPlayer():setAttr("HP", instance(self):getVariable("V215"))
end

function Actions:readYellowKeys()
    self:setFlag("V136", sceneOf(self):getPlayer():getItemCount("KEY_Y"))
end

local function randomPassableCells(map, left, top, right, bottom)
    local cells = {}
    for x = left, right do
        for y = top, bottom do
            local pos = sf.Vector2i.new(x,y)
            if terrainPassable(map,pos) then cells[#cells+1] = pos end
        end
    end
    return cells
end

function Actions:jumpToCell(x, y)
    Motion.Travel(self, sf.Vector2i.new(x, y), true)
end

function Actions:playerJumpTo(event)
    Motion.Travel(sceneOf(self):getPlayer(), Motion.LogicalPosition(target(self, event)), true)
end

function Actions:jumpRandom(distance)
    local cells = randomPassableCells(self:getMap(), 7, 2, 17, 12)
    local player = sceneOf(self):getPlayer():getMapCell()
    for _ = 1, 10 do
        local cell = assert(cells[math.random(#cells)])
        if distance == 0 or math.abs(cell.x - player.x) + math.abs(cell.y - player.y) > distance then
            Motion.Travel(self, cell, true)
            return
        end
    end
end

function Actions:scatterTrialDoors()
    local cells = randomPassableCells(self:getMap(), 0, 0, 19, 14)
    for event = 10, 12 do
        for _ = 1, 7 do
            -- Spawn records keep the template origin; the random relocation is temporary.
            local clone = assert(self:spawnCopies(event, 1, -1, -1))
            Motion.Land(clone, cells[math.random(#cells)])
        end
    end
end

function Actions:relocateDoor()
    local cells = randomPassableCells(self:getMap(), 7, 2, 17, 12)
    local p = assert(cells[math.random(#cells)])
    self:placeActor(0, p.x, p.y)
end

function Actions:ascendPassage(targetFloor, interval)
    local scene = sceneOf(self)
    local inst = instance(self)
    local op = Engine.AsyncOperation.new()
    local function climb()
        local floor = inst:getVariable("V2") + 1
        inst:setVariable("V2", floor)
        scene:addTimer(interval, function ()
            inst:setVariable("V131", (inst:getVariable("V131") or 0) + 1)
            scene:refreshTowerHUD()
            if floor < targetFloor then
                climb()
            else
                op:complete(true)
            end
        end)
    end
    climb()
    return op
end

function Actions:transferPassage(map, x, y, delay, fade, hold)
    sceneOf(self).towerTransfer = { map, x, y, { delay = delay, fade = fade, hold = hold } }
end

function Actions:copyAround(event, radius)
    local source = target(self, event)
    if instance(self):getVariable(source.localPrefix .. "E") == 1 then return end
    source:setLocal("E", true)
    local p = source:getMapCell()
    copyCells(self, event, math.max(6, p.x-radius), math.max(1, p.y-radius),
        math.min(18, p.x+radius), math.min(13, p.y+radius), false, true)
end

function Actions:coverMap(event)
    copyCells(self, event, 7, 2, 17, 12, false)
end

function Actions:fillWalls(event)
    copyCells(self, event, 7, 2, 17, 12, true)
end

function Actions:waitUntilFrame(frame)
    local scene = sceneOf(self)
    self.sequenceStart = self.sequenceStart or scene.towerElapsed
    local deadline = self.sequenceStart + frame / 40
    return Engine.AsyncOperation.new(function (op)
        if scene.towerElapsed >= deadline then op:complete(true) end
    end)
end

function Actions:jumpToPlayer(event)
    local actor = target(self, event)
    if not actor.page or actor.page.texture == "" then return end
    Motion.Travel(actor, sceneOf(self):getPlayer():getMapCell(), true)
end

function Actions:cyclePositions(events, jump)
    local actors, positions = {}, {}
    for token in events:gmatch("%d+") do
        local actor = target(self, tonumber(token))
        actors[#actors + 1] = actor
        positions[#positions + 1] = Motion.LogicalPosition(actor)
    end
    for i, actor in ipairs(actors) do
        Motion.Travel(actor, positions[i % #actors + 1], jump)
    end
end

function Actions:refreshDamage()
    sceneOf(self):clearFloorMapPreviewCache()
end

function Actions:openShop()
    local Shop = require("Source.Tower.Shop")
    return Shop.Open(sceneOf(self), self)
end

function Actions:eraseUntilExit()
    self.erased = true
end

return Actions
