-- Run from the project root: bin/Debug/Main "$PWD/Tools/Tests/settlement.lua"
-- Use real Lua bindings and completed/cancelled operations, without opening a
-- window, touching TowerHistory.json or sending any network requests.
local Engine = require("Engine")
local upload = require("ScoreUpload")
local Locale = require("Source.Locale.Core")
Locale.Init()

local requests, failures, response, busy
upload.start = function (form)
    requests[#requests + 1] = form
    return not busy
end
upload.poll = function () return response end
package.loaded["Source.Tower.History"] = {
    Failures = function () return failures end,
    RecordFailure = function () failures = failures + 1 end
}
package.loaded.GlobalCore = {
    ScreenEffects = { changeScreenTone = function () end, flashScreen = function () end },
}
local Progress = require("Source.Tower.Progress")
local Settlement = require("Source.Tower.Settlement")
local function noop() end

local function begin(hp, count, ending)
    requests, failures, response, busy = {}, count, nil, false
    local variables = { V19 = ending, TowerPlaySeconds = 74.2, TowerSteps = 127 }
    local scene = {
        towerElapsed = 0, towerDefeat = true,
        inst = {
            getVariable = function (_, name) return variables[name] end,
            setVariable = function (_, name, value) variables[name] = value end,
        },
        player = {
            attributes = { HP = hp, EXP = 9, GOLD = 17, ATK = 4, DEF = 8, LEVEL = 2 },
            setForbiddenMoving = noop,
        },
        playBgm = noop,
        _playerHUD = { setVisible = noop },
        _windows = { openPlayerName = function (_, forScore)
            assert(forScore)
            return Engine.AsyncOperation.new()
        end },
    }
    function scene:addTimer(_, callback)
        self.callback = callback
        return Engine.AsyncOperation.new()
    end
    function scene:showMessage(_, message)
        self.message = message
        return Engine.AsyncOperation.new()
    end
    function scene:showSelection(title, options)
        self.title, self.options = title, options
        return Engine.AsyncOperation.new()
    end
    Progress.Update(scene, 0.01)
    Progress.Update(scene, 0.01)
    scene.callback()
    return scene
end

local function finish(scene, result)
    scene.towerEnding.wait:complete(result)
    return Settlement.Update(scene, scene.towerEnding)
end

local function board(index, count)
    local scene = begin(1200, count, 3)
    assert(scene.message == "{TOWER_VICTORY}" and failures == count)
    assert(not finish(scene, true) and #scene.options == 4)
    assert(scene.options[2]:find("被坑死次数最少榜", 1, true))
    assert(not finish(scene, index))
    return scene
end

local function decode(form)
    local result = {}
    for key, value in form:gmatch("([%w_]+)=([^&]*)") do
        assert(not result[key])
        result[key] = value:gsub("%%(%x%x)", function (hex) return string.char(tonumber(hex, 16)) end)
    end
    return result
end

for _, case in ipairs({
    { 0, 3, 1200, "生命榜" }, { 1, 3, -3, "被坑死次数最少榜" }, { 2, 3, 3, "被坑死次数最多榜" },
    { 1, 0, 0, "被坑死次数最少榜" }, { 2, 0, 0, "被坑死次数最多榜" }
}) do
    local scene = board(case[1], case[2])
    local name = case[1] == 0 and "" or "盐铁 +&=%"
    assert(not finish(scene, name) and #requests == 0)
    assert(not finish(scene, 0))
    for _ = 1, 5 do Progress.Update(scene, 0.01) end
    assert(#requests == 1 and scene.player.attributes.HP == 1200 and failures == case[2])
    local form = decode(requests[1])
    assert(form.type == "score" and form.name == "51_FUCK" and form.platform == PLATFORM)
    assert(form.ending == case[4] and form.hp == tostring(case[3]) and form.username == name)
    assert(form.totalTime == "74" and form.steps == "127" and form.route == "" and form.hard == "")
    response = '{"code":0}'
    Progress.Update(scene, 0.01)
    assert(scene.message == "{TOWER_SCORE_OK}" and finish(scene, true) and #requests == 1)
end

for _, case in ipairs({ { 0, 3 }, { 0, 1 }, { 1200, 1 }, { 1200, 0 } }) do
    local scene = begin(case[1], 7, case[2])
    assert(scene.message == "{TOWER_DEFEAT}" and finish(scene, true))
    assert(failures == 8 and not scene.options and #requests == 0)
end

for _, index in ipairs({ -1, 3 }) do
    local scene = begin(1200, 0, 3)
    assert(not finish(scene, true) and finish(scene, index) and #requests == 0)
end
assert(finish(board(0, 0), false) and #requests == 0)
local cancel = board(0, 0)
assert(not finish(cancel, "") and finish(cancel, 1) and #requests == 0)
local dead = board(1, 4)
assert(not finish(dead, "Test"))
dead.player.attributes.HP = 0
assert(finish(dead, 0) and #requests == 0)

for _, body in ipairs({ '{"code":1}', "invalid json", "", "timeout", "busy" }) do
    local scene = board(2, 4)
    busy = body == "busy"
    assert(not finish(scene, "") and not finish(scene, 0))
    if body == "timeout" then
        scene.towerEnding.deadline = 0
    else
        response = body
    end
    Progress.Update(scene, 0.01)
    assert(scene.message == (body == '{"code":1}' and "{TOWER_SCORE_FAILED}" or "{TOWER_SCORE_UNKNOWN}"))
    assert(finish(scene, true) and #requests == 1)
end
print("Settlement tests passed")
