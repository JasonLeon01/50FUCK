local Engine = require("Engine")
local Locale = require("Source.Locale.Core")
local History = require("Source.Tower.History")
local PlayStats = require("Source.Tower.PlayStats")
local Upload = require("ScoreUpload")
local json = require("cjson.safe")

local Settlement = {}
local LOC = Locale.ApplyStringLocaleFormat
local boards = { "TOWER_SCORE_HP", "TOWER_SCORE_FEWEST", "TOWER_SCORE_MOST" }

function Settlement.IsVictory(scene)
    return scene.inst:getVariable("V19") == 3 and scene.player.attributes.HP > 0 and not scene._gameOverRequest
end

-- Freeze the run before the ending dialogue. Only the form's hp field can be negative.
local function snapshot(scene)
    local p = scene.player.attributes
    local failures = assert(math.tointeger(History.Failures()))
    return {
        scores = { p.HP, -failures, failures },
        fields = {
            type = "score", name = PlayStats.name, platform = PLATFORM, hard = PlayStats.hard, base64 = 0,
            lv = p.LEVEL, atk = p.ATK, def = p.DEF, mdef = 0, money = p.GOLD, experience = p.EXP,
            steps = scene.inst:getVariable("TowerSteps") or 0,
            totalTime = math.floor(scene.inst:getVariable("TowerPlaySeconds") or 0),
            seed = 0, route = ""
        }
    }
end

local function encodeForm(fields)
    local parts = {}
    for key, value in pairs(fields) do
        local encoded = tostring(value):gsub("([^A-Za-z0-9_.~-])", function (byte)
            return string.format("%%%02X", string.byte(byte))
        end)
        parts[#parts + 1] = key .. "=" .. encoded
    end
    return table.concat(parts, "&")
end

---@class Source.Tower.Settlement.State
---@field stage string
---@field run { scores: integer[], fields: table<string, string|number> }?
---@field wait Engine.AsyncOperation
---@field deadline number?

---@return Source.Tower.Settlement.State
function Settlement.Begin(scene, victory)
    local state = { stage = "intro", run = victory and snapshot(scene) or nil }
    state.wait = scene:addTimer(1.5, function ()
        state.wait = scene:showMessage("", victory and "{TOWER_VICTORY}" or "{TOWER_DEFEAT}")
    end)
    return state
end

local function showResult(scene, state, body)
    local result = body and json.decode(body)
    local message = "{TOWER_SCORE_UNKNOWN}"
    if type(result) == "table" and type(result.code) == "number" then
        message = result.code == 0 and "{TOWER_SCORE_OK}" or "{TOWER_SCORE_FAILED}"
    end
    state.stage = "result"
    state.wait = scene:showMessage("", message)
end

-- Advance one completed UI action at a time. True returns to the title.
function Settlement.Update(scene, state)
    if state.stage == "upload" then
        local body = Upload.poll()
        if body ~= nil or perfCounter() >= state.deadline then
            showResult(scene, state, body)
        end
        return false
    end
    local status = state.wait:getStatus()
    if status == Engine.AsyncOperation.PENDING then return false end
    local run = state.run
    if status ~= Engine.AsyncOperation.COMPLETED or not run or state.stage == "result" then
        return true
    end
    if not Settlement.IsVictory(scene) then return true end

    if state.stage == "intro" then
        local options = {}
        for i, key in ipairs(boards) do
            options[i] = string.format(LOC("TOWER_SCORE_OPTION"), LOC(key), run.scores[i])
        end
        options[4] = "{TOWER_SCORE_SKIP}"
        state.stage = "board"
        state.wait = scene:showSelection(string.format(LOC("TOWER_SCORE_TITLE"), run.scores[1], run.scores[3]), options)
    elseif state.stage == "board" then
        -- WindowMessage returns a zero-based option, or -1 on cancel.
        local index = state.wait:getResult() + 1
        if not boards[index] then return true end
        -- Server ending IDs remain Chinese regardless of the player's language.
        run.fields.ending = Locale.GetLocaleContent("zh_CN", boards[index])
        run.fields.hp = run.scores[index]
        state.stage = "name"
        state.wait = scene._windows:openPlayerName(true)
    elseif state.stage == "name" then
        local name = state.wait:getResult()
        if type(name) ~= "string" then return true end
        run.fields.username = name
        local title = string.format(LOC("TOWER_SCORE_OPTION"), run.fields.ending, run.fields.hp)
        state.stage = "confirm"
        state.wait = scene:showSelection(title, {
            name == "" and "{TOWER_SCORE_ANONYMOUS}" or "{TOWER_SCORE_CONFIRM}", "{TOWER_SCORE_SKIP}"
        })
    elseif state.stage == "confirm" then
        if state.wait:getResult() ~= 0 then return true end
        if Upload.start(encodeForm(run.fields)) then
            state.stage = "upload"
            state.deadline = perfCounter() + 15
            -- The result replaces this dialogue, even if the player already dismissed it.
            state.wait = scene:showMessage("", "{TOWER_SCORE_SENDING}")
        else
            showResult(scene, state, nil)
        end
    end
    return false
end

return Settlement
