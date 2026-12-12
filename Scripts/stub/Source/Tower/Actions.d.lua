---@meta Source.Tower.Actions

---@class Source.Tower.Page
---@field speed     number?
---@field charge    boolean?
---@field monster   integer?
---@field texture   string
---@field interactionOnly boolean?
---@field rect      integer[]?
---@field turnOnMove boolean?
---@field solid     boolean
---@field animated  boolean
---@field trigger   string
---@field opacity   integer
---@field breakable boolean?
---@field yellowDoor boolean?
---@field passageTile boolean?
---@field terrainPassable boolean?
---@field decoration boolean?
---@field discardWaveCopy boolean?
---@field quickOpen boolean?
---@field patrolStartDelay number?
---@field requires  table<string, integer>

---@class Source.Tower.Actions
---@field localPrefix               string
---@field page                      Source.Tower.Page?
---@field wakeTowerTick fun(self: Source.Tower.Actions)
---@field erased boolean?
---@field graphicRect integer[]?
---@field pageGraphic Engine.Actor?
---@field profile                   string
---@field sequenceStart             number?
---@field executing                 boolean?
---@field route                     table?
---@field patrol                    table?
---@field wave                      table?
---@field attributes                Source.Configs.GeneralDataTypes.EnemyAttributeSet
---@field getMap                    fun(self: Source.Tower.Actions): GameMap
---@field getPosition               fun(self: Source.Tower.Actions): sf.Vector2f
---@field getMapCell fun(self: Source.Tower.Actions): sf.Vector2i
---@field getMapPosition            fun(self: Source.Tower.Actions): sf.Vector2i
---@field getAbilitySystemComponent fun(self: Source.Tower.Actions): GlobalCore.AbilitySystemComponent
local Actions = {}

---@param key     string
---@param enabled boolean
function Actions:setLocal(key, enabled) end

return Actions
