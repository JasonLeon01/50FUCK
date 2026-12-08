local GlobalCore = require("GlobalCore")
local BattleResultCode = require("Enums.BattleResultCode")
local Battle = require("Source.Gameplay.MotaBattleAbility")
local EnemyText = require("Source.Utils.EnemyText")
local Locale = require("Source.Locale.Core")

---@type fun(value: string): string
local LOC = Locale.ApplyStringLocaleFormat
local Inspection = {}
function Inspection.Values(enemy, player)
    local result = Battle
        .new()
        :calculate(enemy:getAbilitySystemComponent(), GlobalCore.GameplayEventData.new(nil, player))
    local threshold = tonumber(EnemyText.FormatCritical(Battle.CalculateCriticalValue(enemy, player)))
    local critical = threshold and math.max(0, threshold - player.attributes.ATK) or 0
    if result.code == BattleResultCode.CANNOT_DAMAGE then
        critical = math.max(1, enemy.attributes.DEF + 1 - player.attributes.ATK)
    elseif result.data.damage == 0 then
        critical = 0
    end
    local damage = result.code == BattleResultCode.CANNOT_DAMAGE and LOC("TOWER_UNBEATABLE")
        or tostring(result.data.damage)
    return {
        enemy.attributes.MAXHP, enemy.attributes.ATK, result.data.playerAttack.defenderDEF, enemy.attributes.GOLD,
        tostring(critical), damage
    }
end

return Inspection
