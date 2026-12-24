local Engine = require("Engine")
local GameClear = require("Source.GameClear")

local Settlement = {}

function Settlement.IsVictory(scene)
    return scene.inst:getVariable("V19") == 3 and scene.player.attributes.HP > 0 and not scene._gameOverRequest
end

---@class Source.Tower.Settlement.State
---@field pendingClear boolean
---@field wait         Engine.AsyncOperation

---@return Source.Tower.Settlement.State
function Settlement.Begin(scene, victory)
    scene.inst:endPlayTime()
    local state = { pendingClear = victory }
    state.wait = scene:addTimer(1.5, function ()
        state.wait = scene:showMessage("", victory and "{TOWER_VICTORY}" or "{TOWER_DEFEAT}")
    end)
    return state
end

---@param state Source.Tower.Settlement.State
function Settlement.Update(scene, state)
    local status = state.wait:getStatus()
    if status == Engine.AsyncOperation.COMPLETED and state.pendingClear and Settlement.IsVictory(scene) then
        state.pendingClear = false
        state.wait = GameClear.Run()
        status = state.wait:getStatus()
    end
    if status == Engine.AsyncOperation.PENDING then
        return false
    end
    -- A replacement dialogue owns the screen after interrupting settlement.
    return status == Engine.AsyncOperation.COMPLETED or not scene:isDialogueBlocking()
end

return Settlement
