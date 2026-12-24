-- Run from the project root with bin/Debug/Main "$PWD/Tools/Tests/play_stats.lua".
-- Exercise the actual game instance and save codec without player files or a browser.
local starts, begins, ends = 0, 0, 0
---@type number
local elapsed = 0
local bridge = _LUDORK_H5MOTA
bridge.enabled = true
bridge.beginGame = function (newGame, hard, milliseconds)
    assert(hard == "" and begins == ends)
    if newGame then
        starts = starts + 1
    end
    begins = begins + 1
    elapsed = milliseconds
end
bridge.playTime = function ()
    return elapsed
end
bridge.endGame = function ()
    ends = ends + 1
end

-- Only replace the map and player construction that needs graphics and assets.
local function player(data)
    return {
        ID = data.ID,
        setMapPosition = function () end,
        asDict = function ()
            return data
        end,
    }
end

package.loaded["Source.MapActors.Player"] = {
    InitPlayer = function ()
        return player({ ID = "P1" })
    end,
    FromDict = player,
}
package.loaded["Source.System"] = {
    GetStartRegion = function () return "Mota" end,
    GetStartPlayerClassPath = function () return "P1" end,
    GetStartMap = function () return "Opening.json" end,
    GetStartPos = function () return sf.Vector2i.new(0, 0) end,
}

local function checkClock(expectedBegins, expectedEnds, expectedElapsed)
    assert(starts == 1 and begins == expectedBegins and ends == expectedEnds)
    assert(elapsed == expectedElapsed)
end

local GameInstance = require("Source.GameInstance")
local game = GameInstance.new()
game:beginPlayTime()
checkClock(1, 0, 0)
elapsed = 1234.5
game:beginPlayTime()
checkClock(1, 0, 1234.5)
assert(game:asDict(false).variables.H5MotaPlayMs == 1234)
game:endPlayTime()
game:endPlayTime()
checkClock(1, 1, 1234.5)
game:beginPlayTime()
checkClock(2, 1, 1234)
game:endPlayTime()

-- An old slot contains seconds but no H5 timer or composite-world actor records.
game:recordTelepoint("Floor01.json", sf.Vector2u.new(12, 12), "E01")
local legacy = game:asDict(false)
legacy.worldMovedActors = nil
legacy.variables = { TowerPlaySeconds = 1800, TowerSteps = 127, V19 = 2 }

local function resume(slot, expected)
    local instance = GameInstance.FromDict(deepcopy(slot))
    instance:beginPlayTime()
    assert(starts == 1 and elapsed == expected)
    assert(instance:getVariable("TowerSteps") == 127 and instance:getVariable("V19") == 2)
    assert(instance:getVariable("OpeningStage") == 0)
    local point = instance:getTelepointsForMap("Floor01")[1]
    assert(point and point.tag == "E01")
    return instance
end

local loaded = resume(legacy, 1800000)
elapsed = elapsed + 300000
local saved = loaded:asDict(false)
assert(saved.variables.H5MotaPlayMs == 2100000)
loaded:endPlayTime()
resume(saved, 2100000):endPlayTime()
saved.variables.H5MotaPlayMs = 0
resume(saved, 0):endPlayTime()
legacy.variables.TowerPlaySeconds = 74.2
resume(legacy, 74200):endPlayTime()
legacy.variables.TowerPlaySeconds = -10
resume(legacy, 0):endPlayTime()
legacy.variables.TowerPlaySeconds = nil
resume(legacy, 0):endPlayTime()

local before = begins
bridge.enabled = false
local offline = GameInstance.new()
offline:beginPlayTime()
offline:endPlayTime()
checkClock(before, before, 0)
print("Play statistics tests passed")
