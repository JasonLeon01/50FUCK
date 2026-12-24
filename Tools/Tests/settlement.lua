-- Run from the project root with bin/Debug/Main "$PWD/Tools/Tests/settlement.lua".
-- Drive real game-clear tasks and AsyncOperations with scripted UI and a local H5 bridge.
local Engine = require("Engine")
local cjson = require("cjson")
local Locale = require("Source.Locale.Core")
local GameInstance = require("Source.GameInstance")
local updateTasks = rawget(_G, "_LUDORK_STANDARD_UPDATE")
assert(Class.isInstance(updateTasks, "function"))
---@cast updateTasks fun()
local latent = Engine.LatentManager.new()
local bridge = _LUDORK_H5MOTA
local failures, ends, response = 0, 0, 0
---@type table<string, string>[]
local requests = {}
---@type Source.Scenes.SceneMap.SceneMap
local scene
---@type Engine.AsyncOperation
local input
---@type string[]
local options = {}
local currentPrompt = ""
local function noop() end

Locale.Init()
bridge.enabled = true
bridge.beginGame = noop
bridge.endGame = function () ends = ends + 1 end
bridge.playTime = function () return 74200 end
bridge.submit = function (payload)
    local fields = cjson.decode(payload)
    assert(Class.isInstance(fields, "table"))
    ---@cast fields table<string, string>
    requests[#requests + 1] = fields
    return #requests
end
bridge.poll = function (id)
    assert(id == 1)
    return response
end

package.loaded["GlobalFunctions.Context"] = { RequireSceneMap = function () return scene end }
package.loaded["Source.Tower.History"] = {
    Failures = function () return failures end,
    RecordFailure = function () failures = failures + 1 end,
}
local GlobalCore = require("GlobalCore")
package.loaded.GlobalCore = { ScreenEffects = { changeScreenTone = noop } }
local Progress = require("Source.Tower.Progress")
package.loaded.GlobalCore = GlobalCore
local Settlement = require("Source.Tower.Settlement")
local SceneMap = require("Source.Scenes.SceneMap")

local function prompt(kind)
    currentPrompt = kind
    input = Engine.AsyncOperation.new()
    return input
end

local dialogue = {}
function dialogue.showResolvedSelection(_, resolve)
    local _, choices = resolve()
    options = choices
    return prompt("selection")
end
function dialogue.showMessage(_, _, message, _, _, _, locked)
    if message == "H5MOTA_SENDING" then
        assert(locked)
    end
    return prompt(message)
end
function dialogue.cancel(_, operation)
    operation:cancel()
end
function dialogue.isBlocking()
    return input:getStatus() == Engine.AsyncOperation.PENDING
end

local function begin(hp, count, ending)
    options, requests, failures, response, ends = {}, {}, count, 0, 0
    local function callback()
        error("Ending timer was not scheduled")
    end
    local inst = GameInstance.new(true)
    inst:setVariable("V19", ending)
    inst:setVariable("TowerSteps", 127)
    inst:beginPlayTime()
    local stub = setmetatable({
        inst = inst,
        towerElapsed = 0,
        towerDefeat = true,
        player = {
            attributes = { HP = hp, EXP = 9, GOLD = 17, ATK = 4, DEF = 8, LEVEL = 2 },
            setForbiddenMoving = noop,
            setMoveEnabled = noop,
            getMoveEnabled = function () return true end,
            isDestroyed = function () return false end,
        },
        playBgm = noop,
        isGameplayRequestActive = function () return true end,
        _mapInputBlockFrames = 0,
        _playerHUD = { setVisible = noop },
        _windows = {
            openH5MotaName = function () return prompt("name") end,
            dismissH5MotaName = function () input:cancel() end,
        },
        _dialogue = dialogue,
        addTimer = function (_, _, onTimer)
            callback = onTimer
            return Engine.AsyncOperation.new()
        end,
    }, { __index = SceneMap })
    ---@cast stub Source.Scenes.SceneMap.SceneMap
    scene = stub
    Progress.Update(scene, 0.01)
    assert(ends == (bridge.enabled and 1 or 0))
    callback()
end

local function advance()
    latent:update()
    updateTasks()
    return Settlement.Update(scene, assert(scene.towerEnding))
end

local function answer(result)
    assert(input:getStatus() == Engine.AsyncOperation.PENDING)
    input:complete(result)
    return advance()
end

local function expectPrompt(kind)
    assert(currentPrompt == kind)
end

local function victory(count)
    begin(1200, count, 3)
    expectPrompt("{TOWER_VICTORY}")
    assert(failures == count)
    assert(not answer(true))
    assert(not advance() and #options == 4)
    expectPrompt("selection")
end

local function board(ending, count)
    victory(count)
    for index, label in ipairs(options) do
        if label:find(ending, 1, true) then
            assert(not answer(index - 1) and currentPrompt == "name")
            return
        end
    end
    error("Missing board: " .. ending)
end

local function confirm(name)
    assert(not answer(name) and #requests == 0)
    expectPrompt("selection")
    assert(not answer(0))
    expectPrompt("H5MOTA_SENDING")
    assert(not advance() and #requests == 1)
    return requests[1]
end

for _, case in ipairs({
    { "生命榜", 3, 1200 },
    { "被坑死次数最少榜", 3, -3 },
    { "被坑死次数最多榜", 3, 3 },
    { "被坑死次数最少榜", 0, 0 },
    { "被坑死次数最多榜", 0, 0 },
}) do
    local ending, count, score = table.unpack(case)
    board(ending, count)
    local name = ending == "生命榜" and "" or "盐铁 +&=%"
    local form = confirm(name)
    assert(form.ending == ending and form.hp == tostring(score) and form.username == name)
    assert(form.steps == "127" and form.route == "" and form.lv == "2" and form.money == "17")
    assert(scene.player.attributes.HP == 1200 and failures == count and ends == 1)
    response = 1
    assert(not advance() and currentPrompt == "H5MOTA_SUCCESS")
    assert(answer(true) and #requests == 1)
end

for _, case in ipairs({ { 0, 3 }, { 0, 1 }, { 1200, 1 }, { 1200, 0 } }) do
    begin(case[1], 7, case[2])
    assert(currentPrompt == "{TOWER_DEFEAT}" and answer(true))
    assert(failures == 8 and #options == 0 and #requests == 0)
end

for _, index in ipairs({ -1, 3 }) do
    victory(0)
    assert(answer(index) and #requests == 0)
end
board("生命榜", 0)
assert(answer(nil) and #requests == 0)
board("生命榜", 0)
assert(not answer("") and answer(1) and #requests == 0)
board("生命榜", 0)
assert(not answer("Test"))
scene.player.attributes.HP = 0
assert(answer(0) and #requests == 0)

for code, message in pairs({ [2] = "H5MOTA_FAILED", [3] = "H5MOTA_UNKNOWN" }) do
    board("生命榜", 4)
    confirm("")
    response = code
    assert(not advance() and currentPrompt == message)
    assert(answer(true) and #requests == 1)
end

-- An interruption must dismiss the signature or abandon the outstanding response.
board("生命榜", 4)
local signature = input
scene:showMessage("", "other")
assert(not advance() and signature:getStatus() == Engine.AsyncOperation.CANCELLED)
assert(answer(true) and #requests == 0)
board("生命榜", 4)
confirm("")
scene:showMessage("", "other")
response = 1
assert(not advance() and currentPrompt == "other" and #requests == 1)
assert(answer(true))

bridge.enabled = false
begin(1200, 0, 3)
expectPrompt("{TOWER_VICTORY}")
assert(answer(true))
assert(#options == 0 and #requests == 0 and failures == 0)
print("Settlement tests passed")
