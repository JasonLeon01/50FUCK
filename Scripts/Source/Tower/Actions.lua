local Engine = require("Engine")
local GlobalCore = require("GlobalCore")
local BattleResultCode = require("Enums.BattleResultCode")
local Motion = require("Source.Tower.Motion")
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
    instance(self):setVariable(name, value)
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
        return instance(self):getVariable(self.localPrefix .. "A") == 1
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

function Actions:giveItem(item, count)
    local player = sceneOf(self):getPlayer()
    if count < 0 then
        player:removeItem(item, -count)
    else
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
    Motion.Land(actor, sf.Vector2i.new(x, y))
end

function Actions:startRoute(event, route)
    local actor = target(self, event)
    actor.route = Motion.Create(route)
    self.movingActors = self.movingActors or {}
    self.movingActors[actor] = true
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
    for _, actor in ipairs(self:getMap():getAllActors()) do
        if isTowerActor(actor) then
            ---@cast actor Source.MapActors.TowerEvent | Source.MapActors.TowerEnemy
            -- The movement system already persists each landing. Never
            -- overwrite it with an in-between snapshot from a parallel event.
            local route = actor.route or actor.patrol
            if not (route and route.from) and not (actor.wave and actor.wave.step) then
                sceneOf(self):recordActorPosition(actor, actor:getMapPosition())
            end
        end
    end
end

function Actions:openGate(key)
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
    local player = sceneOf(self):getPlayer()
    -- XP Enemy_property applies these item effects at combat time. Keep
    -- database values and the Enemy Book's non-committing previews unchanged.
    local monster = assert(self.page).monster
    local cross = (monster == 11 or monster == 18 or monster == 19) and player:hasItem("Cross")
    local dagger = monster == 33 and player:hasItem("Dagger")
    local event = GlobalCore.GameplayEventData.new(player, player, Constants.COMBAT_BATTLE_EVENT, {
        commit = false,
        playerAttackScale = dagger and 0.5 or 1.0,
        enemyAttackScale = cross and 2.0 or 1.0
    })
    local result = assert(self:getAbilitySystemComponent():tryActivateAbility(MotaBattleAbility.id, event))
    local scene = sceneOf(self)
    local attack = player:playAttackAnimationAt(scene, self:getPosition())
    self:getMap():addDamageText(tostring(result.data.damage), player:getPosition(), player)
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

function Actions:playEffect(event, animation)
    local actor = target(self, event)
    local Data = require("Global.Data")

    local key = animation == 1 and "attack" or string.format("Tower%02d", animation)
    local clip = GlobalCore.Animation.new(Data.GetAnimation(key), true)
    local pos = actor:getPosition()
    local offset = animation == 7 and 0 or animation == 11 and 32 or 16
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
    local pos = self:getMapPosition()
    local function near(other)
        return math.abs(other.x - pos.x) <= radius and math.abs(other.y - pos.y) <= radius
    end
    for _, actor in ipairs(map:getAllActors()) do
        if isTowerActor(actor) and near(actor:getMapPosition()) then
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
    local hit = near(sceneOf(self):getPlayer():getMapPosition())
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
        actor:setMapPosition(x < 0 and source:getMapPosition() or sf.Vector2i.new(x, y))
        map:spawnActor(actor, "default")
        scene:recordAddedActor(actor)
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
    actor.ID = id
    for _, key in ipairs({ "MAXHP", "ATK", "DEF", "GOLD", "EXP" }) do
        actor:setAttr(key, data[key])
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
