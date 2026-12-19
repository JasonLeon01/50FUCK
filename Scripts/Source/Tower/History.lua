local Engine = require("Engine")
local GlobalCore = require("GlobalCore")

local History = {}
local path = Engine.getUserDataPath() .. "/TowerHistory.json"
local data = os.path.isfile(path) and Engine.loadData(path) or { failures = 0, markers = {} }
assert(Class.isInstance(data, "table"))
---@cast data table<string, Engine.RuntimeDataValue>
local marks = data.markers
---@cast marks table<string, integer[][]>

function History.Failures()
    return data.failures
end

function History.RecordFailure()
    data.failures = assert(math.tointeger(data.failures)) + 1
    Engine.saveData(path, data)
end

-- Native builds have no access to the portal's browser login or localStorage.
function History.AddPlayTime(milliseconds)
    data.playTimeMs = (data.playTimeMs or 0) + milliseconds
    -- Stats must not interrupt gameplay if local storage is temporarily unavailable.
    pcall(Engine.saveData, path, data)
end

function History.Markers(floor)
    return marks["Floor" .. floor] or {}
end

function History.Toggle(floor, x, y)
    local markers = History.Markers(floor)
    local found = false
    for index, marker in ipairs(markers) do
        if marker[1] == x and marker[2] == y then
            table.remove(markers, index)
            found = true
            break
        end
    end
    local sound = found and "003-System03" or #markers >= 10 and "004-System04" or "002-System02"
    GlobalCore.AudioManager.playSound(
        "/Game/Assets/Sounds/" .. sound .. ".wav",
        Engine.SoundFilter.new({
            volume = 80,
            pitch = 1.0
        })
    )
    if not found and #markers < 10 then
        markers[#markers + 1] = { x, y }
    end
    marks["Floor" .. floor] = markers
    Engine.saveData(path, data)
end

return History
