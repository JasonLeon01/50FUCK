local Engine = require("Engine")
local GlobalCore = require("GlobalCore")
local BattleResultCode = require("Enums.BattleResultCode")
local Motion = require("Source.Tower.Motion")
local MotaBattleAbility = require("Source.Gameplay.MotaBattleAbility")
local Constants = require("Source.Configs.GameplayConstants")
local Audio = GlobalCore.AudioManager
local Actions = {}

local function sceneOf(actor)
    return actor:getMap():getScene()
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
    local player = self:getMap():getPlayer()
    if test == "A" then
        return instance(self):getVariable(self.localPrefix .. "A") == 1
    end
    if test == "GOLD" then
        return player.attributes.GOLD >= amount
    end
    return player:getItemCount(test) >= amount
end

function Actions:changeStat(stat, delta)
    local player = self:getMap():getPlayer()
    player:setAttr(stat, math.max(0, player:getAttr(stat, true) + delta))
    if stat == "HP" then
        self:getMap():addDamageText(tostring(-delta), player:getPosition(), player)
    end
end

function Actions:collectStat(stat, amount)
    self:playSound("/Game/Assets/Sounds/item.wav", 80)
    self:changeStat(stat, amount)
    self:setLocal("A", true)
end

function Actions:giveItem(item, count)
    local player = self:getMap():getPlayer()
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
        return sceneOf(self):showMessage(data.name, data.desc)
    end
    return finished()
end

function Actions:weaken(percent)
    local player = self:getMap():getPlayer()
    for _, key in ipairs({ "ATK", "DEF" }) do
        player:setAttr(key, math.floor(player:getAttr(key, true) * percent / 100))
    end
end

function Actions:playSound(file, volume, pitch)
    Audio.playSound(file, Engine.SoundFilter.new({ volume = volume, pitch = pitch or 1.0 }))
end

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
    actor:setMapPosition(sf.Vector2i.new(x, y))
    sceneOf(self):recordActorPosition(actor, actor:getMapPosition())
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
        if actor.profile and actor.page then
            sceneOf(self):recordActorPosition(actor, actor:getMapPosition())
        end
    end
end

function Actions:openGate(key)
    self:playSound("/Game/Assets/Sounds/door.wav", 80)
    if key ~= "" and not self:getMap():getPlayer():removeItem(key, 1) then
        return finished()
    end
    self:startRoute(0, "faceLeft,faceLeft,faceLeft,faceRight,faceRight,faceRight,faceUp,faceUp,faceUp")
    return Engine.AsyncOperation.new(function (op)
        if not self.route then
            self:setLocal("A", true)
            op:complete(true)
        end
    end)
end

function Actions:fight()
    local player = self:getMap():getPlayer()
    local event = GlobalCore.GameplayEventData.new(player, player, Constants.COMBAT_BATTLE_EVENT, { commit = true })
    local result = self:getAbilitySystemComponent():tryActivateAbility(MotaBattleAbility.id, event)
    local scene = sceneOf(self)
    player:playAttackAnimationAt(scene, self:getPosition())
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
    player:addAttr("GOLD", gold)
    self:setLocal("A", true)
    return scene:addTimer(0.15, function () end, false)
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
        if actor.profile and near(actor:getMapPosition()) then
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
    local hit = near(map:getPlayer():getMapPosition())
    self:playEffect(hit and -1 or 0, animation)
    if hit then
        self:defeat()
    end
end

function Actions:checkDefeat()
    if self:getMap():getPlayer().attributes.HP <= 0 then
        self:defeat()
    end
end

function Actions:defeat()
    sceneOf(self).towerDefeat = true
end

function Actions:spawnCopies(event, count, x, y)
    local Data = require("Global.Data")
    local source = target(self, event)
    local scene = sceneOf(self)
    local map = self:getMap()
    local inst = instance(self)
    for _ = 1, count do
        local serial = (inst:getVariable("SpawnSerial") or 0) + 1
        inst:setVariable("SpawnSerial", serial)
        local actor = Data.GenActorFromClassPath("Data.Blueprints.Tower." .. source.profile, nil, source.ID and { ID = source.ID } or nil)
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
            if map:isPassable(map:getPlayer(), pos) and #map:getOverlapsAt(x, y, map:getPlayer()) == 0 then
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
    actor.ID = id
    for _, key in ipairs({ "MAXHP", "ATK", "DEF", "GOLD", "EXP" }) do
        actor:setAttr(key, data[key])
    end
end

function Actions:refreshDamage()
    sceneOf(self):clearFloorMapPreviewCache()
end

function Actions:openShop()
    local inst = instance(self)
    local ref = {
        get = function () return inst:getVariable("ShopPrice") end,
        set = function (_, value)
            local count = inst:getVariable("V29") + 1
            inst:setVariable("V29", count)
            inst:setVariable("ShopPrice", value + count * 20)
        end
    }
    return sceneOf(self):openAttrShop(self, "{TOWER_SHOP}", "{TOWER_PRICE}", { ATK = 2, DEF = 4, HP = 400 }, ref, 0, "GOLD")
end

function Actions:eraseUntilExit()
    self.erased = true
end

return Actions
