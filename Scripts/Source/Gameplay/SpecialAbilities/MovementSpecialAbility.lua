local GlobalCore = require("GlobalCore")
local Special = require("Enums.GeneralData.Special")
local GameplayConstants = require("Source.Configs.GameplayConstants")
local MovementResultCode = require("Enums.MovementResultCode")

local GameplayAbility = GlobalCore.GameplayAbility
local GameplayAbilityResult = GlobalCore.GameplayAbilityResult

---@class (partial) Source.Gameplay.SpecialAbilities.MovementSpecialAbility
local MovementSpecialAbility = {}

---@param specialID string
---@param magnitude any
function MovementSpecialAbility:init(specialID, magnitude)
    GameplayAbility.init(self, {})
    self.id = GameplayConstants.SPECIAL_PREFIX .. specialID
    self.triggerTags = {
        GameplayConstants.MOVEMENT_QUERY_HAZARD_EVENT, GameplayConstants.MOVEMENT_QUERY_HAZARD_BOUNDS_EVENT
    }
    self._specialID = specialID
    self._magnitude = magnitude
end

-- These XP specials contribute the same amount to each of the four neighbouring cells.
function MovementSpecialAbility:getFixedAdjacentSource(enemy)
    ---@cast enemy Source.MapActors.Enemy & { profile: string? }
    if enemy.profile and (self._specialID == Special.Domain or self._specialID == Special.Blockade) then
        return { enemy = enemy, special = self._specialID, damage = self._magnitude }
    end
end

function MovementSpecialAbility:activate(_abilitySystem, eventData)
    local radius = 1
    local tower = _abilitySystem:getOwner().profile ~= nil
    if self._specialID == Special.Domain and not tower then
        assert(math.type(self._magnitude) == "integer", "Domain special magnitude must be an integer")
        radius = math.max(1, self._magnitude)
    end
    if eventData.eventTag == GameplayConstants.MOVEMENT_QUERY_HAZARD_BOUNDS_EVENT then
        return assert(GameplayAbilityResult.Success(MovementResultCode.HAZARD_BOUNDS, { radius = radius }))
    end
    local active = false
    if self._specialID == Special.Domain then
        active = tower and eventData.payload.distance == 1 or not tower and eventData.payload.distance <= radius
    elseif self._specialID == Special.Blockade then
        active = eventData.payload.distance == 1
    elseif self._specialID == Special.Flank then
        active = true
    end
    local damage = eventData.payload.damagePerRound
    if tower and self._specialID ~= Special.Flank then damage = self._magnitude end
    return assert(GameplayAbilityResult.Success(MovementResultCode.HAZARD, {
            active = active,
            special = self._specialID,
            magnitude = self._magnitude,
            damage = active and damage or 0
        }))
end

return class(MovementSpecialAbility, GameplayAbility)
