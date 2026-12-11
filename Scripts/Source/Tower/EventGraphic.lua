local Engine = require("Engine")
local GlobalCore = require("GlobalCore")

local EventGraphic = {}
local spacer = "/Game/Assets/Characters/Tower/Trigger.png"

-- Sprite_Character draws at screen_x/screen_y (cell top left + 16,+32)
-- with its origin at floor(frameWidth/2), frameHeight.
function EventGraphic.Anchor(rect)
    return sf.Vector2f.new(16, 32), sf.Vector2f.new(math.floor(rect[3] / 2), rect[4])
end

-- XP characters occupy one map cell even when their sheet extends across several.
function EventGraphic.Apply(actor, file, rect, hue, opacity)
    actor.graphicRect = rect
    local wide = rect[3] > 32 or rect[4] > 32
    if wide and not actor.largeGraphic then
        local child = Engine.Actor.new(nil, nil, actor:getMapTag() .. "_graphic")
        actor:addChild(child)
        local map = actor:getMap()
        map:spawnActor(child, map:getActorLayer(actor) or "default", false)
        actor.largeGraphic = child
    end
    if actor.largeGraphic then actor.largeGraphic:setVisible(wide, false) end
    local graphic = actor
    if wide then
        actor:setOrigin(sf.Vector2f.new(0, 0))
        actor:setTranslation(sf.Vector2f.new(0, 0))
        actor:setTexture(GlobalCore.TextureManager.load(spacer), false)
        actor:setTextureRect(sf.IntRect.new(0, 0, 32, 32))
        graphic = actor.largeGraphic
        local translation, origin = EventGraphic.Anchor(rect)
        graphic:setRelativePosition(sf.Vector2f.new(0, 0))
        graphic:setOrigin(origin)
        graphic:setTranslation(translation)
    end
    actor.pageGraphic = graphic ~= actor and graphic or nil
    graphic:setTexture(GlobalCore.TextureManager.load(file ~= "" and file or spacer), false)
    graphic:setTextureRect(sf.IntRect.new(rect[1], rect[2], rect[3], rect[4]))
    graphic:setMaterialParameter("hue", hue or 0)
    graphic:setMaterialParameter("opacity", opacity / 255)
end

function EventGraphic.StartFlashes(actor, tags)
    local pulses = {}
    for _, tag in ipairs(tags) do
        local duration = tonumber(tag.tag:match("^RMTargetFlash:(%d+)$"))
        if duration then pulses[#pulses + 1] = { start = tag.time, duration = duration / 20 } end
    end
    if #pulses > 0 then actor.targetFlashes = { time = 0, pulses = pulses } end
end

function EventGraphic.UpdateFlash(actor, delta)
    local flash = actor.targetFlashes
    if not flash then return end
    flash.time = flash.time + delta
    local amount, pending = 0.0, false
    for _, pulse in ipairs(flash.pulses) do
        local age = flash.time - pulse.start
        if age < pulse.duration then
            pending = true
            if age >= 0 then amount = math.max(amount, 1 - age / pulse.duration) end
        end
    end
    actor:setMaterialParameter("flashAmount", amount)
    if not pending then actor.targetFlashes = nil end
end

return EventGraphic
