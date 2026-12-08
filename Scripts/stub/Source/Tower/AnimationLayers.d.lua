---@meta Source.Tower.AnimationLayers

---@class Source.Tower.AnimationLayers.Cell
---@field file string
---@field additive boolean
---@field x number
---@field y number
---@field sx number
---@field sy number
---@field rotation number
---@field texture sf.Texture?
---@field sprite sf.Sprite?

local AnimationLayers = {}

---@param source Engine.AnimationSourceData
function AnimationLayers.Register(source) end

---@param animation GlobalCore.Animation
---@param position sf.Vector2f
---@return boolean
function AnimationLayers.Draw(animation, position) end

return AnimationLayers
