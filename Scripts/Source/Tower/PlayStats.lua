local Engine = require("Engine")
local Upload = require("ScoreUpload")
local History = require("Source.Tower.History")

-- The portal ID differs from the local application/save directory.
local PlayStats = { name = "51_FUCK", hard = "" }
local web = PLATFORM == "web"
local checkpoint = web and 1000 or 30000

-- This clock is deliberately independent of saves and the score's single-run
-- TowerPlaySeconds. Use real elapsed time even if the game speed changes.
---@class Source.Tower.PlayClock
---@field last number?
---@field pending number
---@field stopped boolean

---@return Source.Tower.PlayClock
function PlayStats.Begin(newGame)
    if newGame then
        Upload.reportStart(PlayStats.name, PLATFORM, PlayStats.hard)
    end
    return { last = Engine.Input.isFocused() and perfCounter() or nil, pending = 0, stopped = false }
end

local function flush(clock, final)
    local ms = math.floor(clock.pending)
    if web then
        Upload.recordTime(PlayStats.name, ms, final)
    elseif ms > 0 then
        History.AddPlayTime(ms)
    end
    clock.pending = clock.pending - ms
end

function PlayStats.Update(clock, finished)
    if not clock or clock.stopped then return end
    local focused = Engine.Input.isFocused()
    local now = perfCounter()
    if focused and clock.last and not Engine.Input.isFocusGained() then
        clock.pending = clock.pending + math.max(0, now - clock.last) * 1000
    end
    if finished or (not focused and clock.last) then
        flush(clock, true)
    elseif clock.pending >= checkpoint then
        flush(clock, false)
    end
    clock.last = focused and now or nil
    clock.stopped = not not finished
end

return PlayStats
