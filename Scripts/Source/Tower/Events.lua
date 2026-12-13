local Engine = require("Engine")
local Pages = require("Source.Configs.TowerPages")
local Contact = require("Source.Tower.Contact")
local Actions = require("Source.Tower.Actions")
local EventGraphic = require("Source.Tower.EventGraphic")
local Motion = require("Source.Tower.Motion")
local Wave = require("Source.Tower.Wave")
local MapClickAutoPath = require("Source.SceneComponents.MapClickAutoPath")

local Actor = Engine.Actor
local Events = {}
---@alias SleepingTowerPages table<Engine.Actor, { profile: string, prefix: string, index: integer, erased: boolean? }>
---@type table<Engine.ActorMapService, SleepingTowerPages>
local sleepingByMap = setmetatable({}, { __mode = "k" })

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

-- XP checks event tile 682 before checking any of the map layers. Derive this
-- layer from event pages on entry/load, including the saved cells of moving enemies.
local function updatePassage(actor, cell)
    local previous = actor.passageCell
    if previous == cell then return end
    local map = actor:getMap()
    actor.passageCell = cell
    if previous then
        local covered = false
        for _, other in ipairs(map:getAllActors()) do
            if other.passageCell == previous then
                covered = true
                break
            end
        end
        if not covered then map:setTerrainTile("passages", previous, nil) end
    end
    if cell then map:setTerrainTile("passages", cell, 298) end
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
    if actor.patrol and actor.patrol.from then
        Motion.Land(actor, current and current.passageTile and actor.patrol.target or actor.patrol.origin)
    end
    actor.pageIndex = index
    actor.page = current
    actor.patrol = nil
    actor.frameClock = 0
    local page = actor.page
    if actor.passageCell or (page and page.passageTile) then
        updatePassage(actor, page and page.passageTile and actor:getMapCell() or nil)
    end
    local visible = page ~= nil and not page.passageTile and (page.interactionOnly or page.texture ~= ""
            or page.trigger ~= "action")
    actor:setVisible(visible, false)
    actor:setCollisionEnabled(page ~= nil and page.solid)
    if not visible or page.interactionOnly then
        return
    end
    EventGraphic.Apply(actor, page.texture, page.rect, page.hue, page.opacity)
    if page.charge then
        actor.speed = 10 * 2 ^ page.speed
        Wave.Join(actor)
    elseif page.patrol then
        actor.patrol = Motion.StartPatrol(page)
    end
end

local function lockMovement(scene)
    local player = scene:getPlayer()
    if not scene.towerMoveLock then
        scene.towerMoveLock = {
            enabled = player:getMoveEnabled(),
            forbidden = player:getForbiddenMoving(),
        }
    end
    scene.towerMoveLock.releasing = false
    player:setForbiddenMoving(true)

    -- Snap to the cell already entered. stop() rounds a partial step to the
    -- nearest cell and can fire another trigger.
    local map = scene:getGameMap()
    if player:isMoving() then
        local cell = player:getMapCell()
        player:setMapPosition(sf.Vector2f.new(cell.x, cell.y))
        player:stop()
    end
    MapClickAutoPath.CancelForMap(map)
    player:setMoveEnabled(false)
    map:updateActorOccupancy(player)
end

-- A touch event may finish synchronously after enabling another actor's
-- autorun page. Leave the lock in place through one full map update.
local function releaseMovement(scene)
    local lock = scene.towerMoveLock
    if not lock or scene.towerOwner or scene.towerTransfer or scene.towerDefeat or scene.player.route
        or scene:isDialogueBlocking() or scene._windows:isBlocking() then
        return
    end
    if not lock.releasing then
        lock.releasing = true
        return
    end
    scene.towerMoveLock = nil
    scene.player:setForbiddenMoving(lock.forbidden)
    scene.player:setMoveEnabled(lock.enabled)
    local stair = scene.towerAscent
    if stair then
        scene.towerAscent = nil
        require("Source.MapActors.Teleporter").goUpstairs(stair)
    end
end

---@param actor     Engine.Actor
---@param sleeping? SleepingTowerPages
local function wake(actor, sleeping)
    local group = sleeping or sleepingByMap[actor:getMap()]
    if group == nil or group[actor] == nil then return end
    group[actor] = nil
    if not actor:isDestroyed() then actor:setTickable(true, false) end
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
    if Contact.IsTouchPage(page) then
        if Contact.IsJumping(actor) or (actor.touchTime == scene.towerElapsed and actor.touchPage == actor.pageIndex) then
            return
        end
        actor.touchTime, actor.touchPage = scene.towerElapsed, actor.pageIndex
    end
    if blocking then
        scene.towerOwner = actor
        lockMovement(scene)
    end
    wake(actor)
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
    return true
end

Events.Begin = begin

local function contact(actor, others, overlap)
    local map = actor:getMap()
    if not table.contains(others, map:getPlayer()) then return end
    refresh(actor)
    if Contact.IsTouchPage(actor.page)
        and (not overlap or (not actor:getCollisionEnabled() and Contact.TerrainPassable(map, actor:getMapCell()))) then
        begin(actor)
    end
end

function Events.AfterTick(scene)
    -- XP checks trigger 2 under a stationary player even when no movement callback
    -- fired (for example after a jump, event-page change or map entry).
    local player = scene.player
    if not scene.towerMoveLock and not scene.towerOwner and not scene.towerTransfer and not scene.towerDefeat
        and not player:isMoving() and not player.route and not scene:isDialogueBlocking()
        and not scene._windows:isBlocking() then
        local map = scene:getGameMap()
        local cell = player:getMapCell()
        local overlaps = map:getOverlaps(player)
        for _, event in ipairs(overlaps) do
            local page = event.page
            if page and page.trigger == "contact" and not page.charge and not event:getCollisionEnabled()
                and not Contact.IsJumping(event) and Motion.LogicalPosition(event) == cell
                and Contact.TerrainPassable(map, cell, overlaps) then
                if begin(event) then break end
            end
        end
    end
    releaseMovement(scene)
end

-- Keep stationary event pages interactive while avoiding a native Blueprint tick per actor.
local function sleep(actor)
    local map = actor:getMap()
    local sleeping = sleepingByMap[map]
    if not sleeping then
        sleeping = setmetatable({}, { __mode = "k" })
        sleepingByMap[map] = sleeping
    end
    sleeping[actor] = {
        profile = actor.profile,
        prefix = actor.localPrefix,
        index = actor.pageIndex,
        erased = actor.erased,
    }
    actor:setTickable(false, false)
end

function Events.WakeChangedPages(map, variables)
    local sleeping = sleepingByMap[map]
    if not sleeping then return end
    for actor, state in pairs(sleeping) do
        local _, index = Events.Resolve(state.profile, variables, state.prefix)
        if not state.erased and index ~= state.index then wake(actor, sleeping) end
    end
end

-- The Lua base always implements onTick to run the tower page state machine.
local function hasCustomTicks(actor)
    local actorType = Class.type(actor)
    while Class.isInstance(actorType, "table") and rawget(actorType, "_GENERATED_CLASS") do
        if rawget(actorType, "onTick") or rawget(actorType, "onLateTick") or rawget(actorType, "onFixedTick") then
            return true
        end
        actorType = rawget(actorType, "__base")
    end
    return false
end

function Events.Install(definition, base)
    definition.profile = ""
    definition.tickable = true
    definition.animatable = false
    definition.wakeTowerTick = wake
    for name, method in pairs(Actions) do
        definition[name] = method
    end
    function definition:onCreate()
        base.onCreate(self)
        self.hasCustomTicks = hasCustomTicks(self)
        self.localPrefix = self:getMap():getScene():getGameInstance():getCurrentMapPath() .. "_"
            .. self:getMapTag() .. "_"
        refresh(self)
        if self.ID then
            local id = self:getMap():getScene():getGameInstance():getVariable(self.localPrefix .. "Monster") or self.ID
            local Data = require("Source.Data")
            self:applyCaptainStats()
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
        -- The victory graph still has to increment the wave counter after setting A.
        if page and page.discardWaveCopy and not self.executing and self:getMapTag():match("^Spawn%d+$") then
            Wave.DiscardCopy(self)
            return
        end
        if not self.hasCustomTicks and not self.route
            and not self.patrol and not self.targetFlashes
            and not self.executing and (not page
                or not page.animated and page.trigger ~= "auto" and page.trigger ~= "parallel") then
            sleep(self)
            return
        end
        EventGraphic.UpdateFlash(self, delta)
        if not page then
            if self.route then Motion.Update(self, delta) end
            return
        end
        if page.animated and not self.route then
            self.frameClock = self.frameClock + delta
            local r = self.graphicRect or page.rect
            local x = (math.floor(self.frameClock * 6) * r[3] + r[1]) % (4 * r[3])
            local graphic = self.pageGraphic or self
            graphic:setTextureRect(sf.IntRect.new(math.floor(x), r[2], r[3], r[4]))
        end
        if not page.charge or self.route then
            Motion.Update(self, delta, begin)
        end
        if page.trigger == "auto" or page.trigger == "parallel" then
            begin(self)
        end
    end
    definition.onCollision = contact
    function definition:onOverlap(others)
        contact(self, others, true)
    end
end

function Events.UpdateWave(scene, delta)
    Wave.Update(scene, delta, begin)
end

return Events
