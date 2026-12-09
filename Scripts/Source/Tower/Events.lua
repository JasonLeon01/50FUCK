local Engine = require("Engine")
local GlobalCore = require("GlobalCore")
local Pages = require("Source.Configs.TowerPages")
local Actions = require("Source.Tower.Actions")
local Motion = require("Source.Tower.Motion")
local Wave = require("Source.Tower.Wave")
local MapClickAutoPath = require("Source.SceneComponents.MapClickAutoPath")

local Actor = Engine.Actor
local Events = {}

local function matches(page, variables, prefix)
    for key, minimum in pairs(page.requires) do
        local variable = #key == 1 and prefix .. key or key
        if (variables[variable] or 0) < minimum then
            return false
        end
    end
    return true
end

function Events.Resolve(profile, variables, prefix)
    local pages = Pages[profile]
    for index = #pages, 1, -1 do
        if matches(pages[index], variables, prefix) then
            return pages[index], index
        end
    end
    return nil, 0
end

local function refresh(actor)
    local instance = actor:getMap():getScene():getGameInstance()
    local current, index = Events.Resolve(actor.profile, instance:getVariables(), actor.localPrefix)
    if actor.erased then
        current, index = nil, 0
    end
    if index == actor.pageIndex then
        return
    end
    if actor.patrol then
        if actor.patrol.from then
            Motion.Land(actor, actor.patrol.origin)
        end
        instance:setVariable(actor.localPrefix .. "Patrol", nil)
    end
    actor.pageIndex = index
    actor.page = current
    actor.patrol = nil
    actor.frameClock = 0
    local page = actor.page
    local visible = page ~= nil and (page.texture ~= "" or page.trigger ~= "action")
    actor:setVisible(visible, false)
    actor:setCollisionEnabled(page ~= nil and page.solid)
    if not visible or page.interactionOnly then
        return
    end
    local texture = page.texture ~= "" and page.texture or "/Game/Assets/Characters/Tower/Trigger.png"
    actor:setTexture(GlobalCore.TextureManager.load(texture), false)
    actor:setTextureRect(sf.IntRect.new(page.rect[1], page.rect[2], page.rect[3], page.rect[4]))
    actor:setMaterialParameter("hue", page.hue or 0)
    actor:setMaterialParameter("opacity", page.opacity / 255)
    if page.charge then
        actor.speed = 10 * 2 ^ page.speed
        Wave.Join(actor)
    elseif page.patrol then
        actor.patrol = Motion.ResumePatrol(actor, page, instance)
    end
end

local function lockMovement(scene)
    local player = scene:getPlayer()
    if not scene.towerMoveLock then
        scene.towerMoveLock = {
            enabled = player:getMoveEnabled(),
            forbidden = player:getForbiddenMoving()
        }
    end
    scene.towerMoveLock.releasing = false
    player:setForbiddenMoving(true)

    -- Stop at the last cell actually entered. Native stop() otherwise
    -- rounds a partial step to the nearest cell and may fire another trigger.
    local map = scene:getGameMap()
    if player:isMoving() then
        player:setMapPosition(player:getMapPosition())
    end
    MapClickAutoPath.CancelForMap(map)
    player:setMoveEnabled(false)
    map:updateActorOccupancy(player)
end

-- A touch event may finish synchronously after enabling another actor's
-- autorun page. Leave the lock in place through one full map update.
function Events.AfterTick(scene)
    local lock = scene.towerMoveLock
    if not lock or scene.towerOwner or scene.towerTransfer or scene.towerDefeat
        or scene.player.route or scene:isDialogueBlocking() or scene._windows:isBlocking() then
        return
    end
    if not lock.releasing then
        lock.releasing = true
        return
    end
    scene.towerMoveLock = nil
    scene.player:setForbiddenMoving(lock.forbidden)
    scene.player:setMoveEnabled(lock.enabled)
end

local function begin(actor)
    local page = actor.page
    if not page or actor.executing or actor.erased or actor:getMap():getScene().towerDefeat then
        return
    end
    if page.charge and not Wave.IsLeader(actor) then
        return
    end
    local scene = actor:getMap():getScene()
    local key = "onPage" .. actor.pageIndex
    if not Actor.HasBlueprintEvent(actor, key) then
        return
    end
    local blocking = page.trigger ~= "parallel"
    if blocking and (scene.towerOwner or scene:isDialogueBlocking() or scene._windows:isBlocking()) then
        return
    end
    if blocking then
        scene.towerOwner = actor
        lockMovement(scene)
    end
    actor.executing = true
    actor.sequenceStart = nil
    Actor.BlueprintEvent(actor, Actor, key, {}, function ()
        actor.executing = false
        if scene.towerOwner == actor then
            scene.towerOwner = nil
        end
        if not actor:isDestroyed() and actor:getMap() == scene:getGameMap() then
            refresh(actor)
        end
    end)
end

local function contact(actor, others)
    local page = actor.page
    if page and (page.trigger == "touch" or page.trigger == "contact")
        and table.contains(others, actor:getMap():getPlayer()) then
        begin(actor)
    end
end

function Events.Install(definition, base)
    definition.profile = ""
    definition.tickable = true
    definition.animatable = false
    for name, method in pairs(Actions) do
        definition[name] = method
    end
    function definition:onCreate()
        base.onCreate(self)
        self.localPrefix = self:getMap():getScene():getGameInstance():getCurrentMapPath() .. "_"
            .. self:getMapTag() .. "_"
        refresh(self)
        if self.ID then
            local id = self:getMap():getScene():getGameInstance():getVariable(self.localPrefix .. "Monster") or self.ID
            local Data = require("Source.Data")
            if id == "SilverBucket" then
                self:addAttr("ATK", self:getMap():getScene():getGameInstance():getVariable("SilverAttackBonus") or 0)
            end
            if self.attributes.name ~= Data.GetGeneralEnemyData(id).name then
                self:changeMonster(0, id)
            end
        end
    end
    function definition:onTick(delta)
        refresh(self)
        local page = self.page
        if not page then
            return
        end
        if page.animated and not self.route then
            self.frameClock = self.frameClock + delta
            local r = page.rect
            local x = (math.floor(self.frameClock * 6) * r[3] + r[1]) % (4 * r[3])
            self:setTextureRect(sf.IntRect.new(math.floor(x), r[2], r[3], r[4]))
        end
        if not page.charge or self.route then
            Motion.Update(self, delta, begin)
        end
        if page.trigger == "auto" or page.trigger == "parallel" then
            begin(self)
        end
    end
    definition.onCollision = contact
    definition.onOverlap = contact
end

function Events.UpdateWave(scene, delta)
    Wave.Update(scene, delta, begin)
end

return Events
