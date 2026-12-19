---@meta ScoreUpload
local ScoreUpload = {}

--- Report a new game without occupying the score request slot.
---@param name string
---@param platform string
---@param hard string
function ScoreUpload.reportStart(name, platform, hard) end

--- Web only. Add foreground milliseconds and optionally sync the cumulative value.
---@param name string
---@param milliseconds integer
---@param flush boolean
function ScoreUpload.recordTime(name, milliseconds, flush) end

--- Starts a single asynchronous form POST to the H5 Mota score endpoint.
---@param form string
---@return boolean started
function ScoreUpload.start(form) end

--- Returns nil while pending, an empty string on failure or the JSON response body.
---@return string?
function ScoreUpload.poll() end

return ScoreUpload
