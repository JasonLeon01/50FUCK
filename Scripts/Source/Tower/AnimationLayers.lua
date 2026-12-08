local Engine = require("Engine")
local GlobalCore = require("GlobalCore")

local AnimationLayers = {}
---@type table<string, table<integer, Source.Tower.AnimationLayers.Cell[]?>?>
local clips = {}

-- The native animation clock and sound tracks still run normally. Only
-- clips marked by the XP importer need unflattened cells at draw time.
local function layerKey(tags)
    for _, marker in ipairs(tags) do
        local key = marker.tag:match("^RMAdd:(.+)$")
        if key then
            return key
        end
    end
end

local function sample(a, b, t)
    return a + (b - a) * t
end

function AnimationLayers.Register(source)
    local key = layerKey(source.timeTags or {})
    if not key then
        return
    end
    local frames = {}
    local rate = source.frameRate
    for _, track in ipairs(source.timeLines) do
        for _, segment in ipairs(track.timeSegments) do
            if segment.type == "frame" then
                local file = assert(source.assets[segment.asset + 1])
                local additive = file:match("_1%.png$") ~= nil
                local first, last = segment.startFrame, segment.endFrame
                local start = math.ceil(first.time * rate - 0.00001)
                local stop = math.ceil(last.time * rate - 0.00001)
                -- Half-open intervals prevent a double exposure at a frame boundary.
                for index = start, stop - 1 do
                    local t = (index / rate - first.time) / (last.time - first.time)
                    local row = frames[index] or {}
                    frames[index] = row
                    row[#row + 1] = {
                        file = file, additive = additive,
                        x = sample(first.position[1], last.position[1], t),
                        y = sample(first.position[2], last.position[2], t),
                        sx = sample(first.scale[1], last.scale[1], t) * (segment.flipX and -1 or 1),
                        sy = sample(first.scale[2], last.scale[2], t),
                        rotation = sample(first.rotation, last.rotation, t)
                    }
                end
            end
        end
    end
    clips[key] = frames
end

function AnimationLayers.Draw(animation, position)
    local key = layerKey(animation:getAllTimeTags())
    if not key then
        return false
    end
    local frames = assert(clips[key], "Missing layered animation: " .. key)
    local row = frames[animation:getFrameIndex()]
    if row then
        local target = GlobalCore.Graphics.getCanvas()
        local states = Engine.CanvasRenderStates()
        for _, cell in ipairs(row) do
            if not cell.sprite then
                local texture = assert(GlobalCore.TextureManager.load(cell.file))
                local size = texture:getSize()
                local sprite = sf.Sprite.new(texture)
                sprite:setOrigin(sf.Vector2f.new(size.x / 2, size.y / 2))
                sprite:setScale(sf.Vector2f.new(cell.sx, cell.sy))
                sprite:setRotation(sf.degrees(cell.rotation))
                -- sf.Sprite borrows the texture. The desktop texture manager
                -- keeps only a weak reference once the load request finishes.
                cell.texture = texture
                cell.sprite = sprite
            end
            cell.sprite:setPosition(sf.Vector2f.new(position.x + cell.x, position.y + cell.y))
            states.blendMode = cell.additive and sf.BlendAdd or sf.BlendAlpha
            target:draw(cell.sprite, states)
        end
    end
    return true
end

return AnimationLayers
