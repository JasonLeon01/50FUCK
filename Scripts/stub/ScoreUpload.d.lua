---@meta ScoreUpload
local ScoreUpload = {}

--- Starts a single asynchronous form POST to the H5 Mota score endpoint.
---@param form string
---@return boolean started
function ScoreUpload.start(form) end

--- Returns nil while pending, an empty string on failure or the JSON response body.
---@return string?
function ScoreUpload.poll() end

return ScoreUpload
