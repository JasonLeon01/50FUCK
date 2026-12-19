-- Run with bin/Release/Main "$PWD/Tools/Tests/play_stats.lua".
-- Neither the live portal nor the player's files are accessed.
local now, focused, regained
local starts, localMs, browserMs, syncs = 0, 0, 0, 0
perfCounter = function () return now end
package.loaded.Engine = {
    Input = {
        isFocused = function () return focused end,
        isFocusGained = function () return regained end,
    },
}
package.loaded.ScoreUpload = {
    reportStart = function (name, platform, hard)
        assert(name == "51_FUCK" and platform == PLATFORM and hard == "")
        starts = starts + 1
    end,
    recordTime = function (name, ms, sync)
        assert(PLATFORM == "web" and name == "51_FUCK" and math.type(ms) == "integer")
        browserMs = browserMs + ms
        if sync then syncs = syncs + 1 end
    end,
}
package.loaded["Source.Tower.History"] = {
    AddPlayTime = function (ms)
        assert(PLATFORM ~= "web" and math.type(ms) == "integer")
        localMs = localMs + ms
    end,
}

for _, platform in ipairs({ "web", "darwin", "win32" }) do
    PLATFORM = platform
    package.loaded["Source.Tower.PlayStats"] = nil
    local stats = require("Source.Tower.PlayStats")
    starts, localMs, browserMs, syncs = 0, 0, 0, 0
    now, focused, regained = 10, true, false
    local clock = stats.Begin(true)
    assert(starts == 1)
    now = 11.125
    stats.Update(clock, false)
    assert(browserMs == (platform == "web" and 1125 or 0) and localMs == 0)
    now = 41.25
    stats.Update(clock, false)
    assert(browserMs + localMs == 31250)
    now, focused = 42, false
    stats.Update(clock, false)
    now = 105
    stats.Update(clock, false)
    now, focused, regained = 111, true, true
    stats.Update(clock, false)
    now, regained = 112.5, false
    stats.Update(clock, true)
    now = 150
    stats.Update(clock, true) -- quit after the ending cannot double count
    assert(browserMs + localMs == 32750)
    assert(syncs == (platform == "web" and 2 or 0))

    clock = stats.Begin(false) -- loading a save resumes timing only
    now = 152.25
    stats.Update(clock, true)
    assert(starts == 1 and browserMs + localMs == 35000)
    clock = stats.Begin(true)
    now = 152.75
    stats.Update(clock, true)
    assert(starts == 2 and browserMs + localMs == 35500)
end
print("Play statistics tests passed")
