local Engine = require("Engine")
local GlobalCore = require("GlobalCore")
local Pages = require("Source.Configs.TowerPages")
local Actions = require("Source.Tower.Actions")
local Motion = require("Source.Tower.Motion")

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

local function refresh(actor)
    local instance = actor:getMap():getScene():getGameInstance()
    local pages = Pages[actor.profile]
    local index = 0
    if not actor.erased then
        for i = #pages, 1, -1 do
            if matches(pages[i], instance:getVariables(), actor.localPrefix) then
                index = i
                break
            end
        end
    end
    if index == actor.pageIndex then
        return
    end
    actor.pageIndex = index
    actor.page = pages[index]
    actor.patrol = nil
    actor.frameClock = 0
    local page = actor.page
    local visible = page ~= nil and (page.texture ~= "" or page.trigger ~= "action")
    actor:setVisible(visible, false)
    actor:setCollisionEnabled(page ~= nil and page.solid)
    if not visible then
        return
    end
    if page.texture ~= "" then
        actor:setTexture(GlobalCore.TextureManager.load(page.texture), false)
        actor:setTextureRect(sf.IntRect.new(table.unpack(page.rect)))
    end
    actor:setColor(sf.Color.new(255, 255, 255, page.texture == "" and 0 or page.opacity))
    if page.patrol then
        actor.patrol = Motion.Create(page.patrol, page)
    end
end

local function begin(actor)
    local page = actor.page
    if not page or actor.executing or actor.erased or actor:getMap():getScene().towerDefeat then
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
        scene:getPlayer():setForbiddenMoving(true)
    end
    actor.executing = true
    Actor.BlueprintEvent(actor, Actor, key, {}, function ()
        actor.executing = false
        if scene.towerOwner == actor then
            scene.towerOwner = nil
            scene:getPlayer():setForbiddenMoving(false)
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
        self.localPrefix = self:getMap():getScene():getGameInstance():getCurrentMapPath() .. "_" .. self:getMapTag() .. "_"
        refresh(self)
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
            self:setTextureRect(sf.IntRect.new(x, r[2], r[3], r[4]))
        end
        Motion.Update(self, delta, begin)
        if page.trigger == "auto" or page.trigger == "parallel" then
            begin(self)
        end
    end
    definition.onCollision = contact
    definition.onOverlap = contact
end

return Events
