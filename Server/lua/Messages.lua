local NetError = require("Common.Enums.NetError")
local NetRpc = require("Common.Enums.NetRpc")
local Phrases = require("Common.MessagePhrases")

local COOLDOWN_MS = 60000
local SAMPLE_COUNT = 5

local function invalid()
    error({ code = NetError.INVALID_ARGUMENT, message = "Invalid map message." })
end

local function allowed(keys, value)
    for _, key in ipairs(keys) do
        if key == value then
            return true
        end
    end
    return false
end

local function categoryFor(mapFile)
    local floor = type(mapFile) == "string" and mapFile:match("^Floor(%d%d)%.json$")
    if not floor or tonumber(floor) > 50 then
        invalid()
    end
    return "messages:" .. mapFile
end

local function messageId(context, requestId)
    if type(requestId) ~= "string" or #requestId ~= 32 or not requestId:match("^[0-9a-f]+$") then
        invalid()
    end
    return "msg_" .. assert(context.AccountId) .. "_" .. requestId
end

---@param context LudorkServer.Context
local function snapshot(context, params)
    if type(params) ~= "table" then
        invalid()
    end
    local category = categoryFor(params.mapFile)
    if params.requestId ~= nil then
        local id = messageId(context, params.requestId)
        return context.Storage:ReadField(id, category, "message")
    end

    local entries = {}
    for _, id in ipairs(context.Storage:ListAccounts(SAMPLE_COUNT, category)) do
        local entry = context.Storage:ReadField(id, category, "message")
        if entry.found then
            entries[#entries + 1] = entry.value
        end
    end
    return { entries = entries }
end

local function validCoordinate(value, size)
    return math.type(value) == "integer" and value >= 0 and value < size
end

---@param context LudorkServer.Context
local function publish(context, requestId, mapFile, x, y, templateKey, wordKey, ...)
    local userId = assert(context.AccountId)
    local category = categoryFor(mapFile)
    local id = messageId(context, requestId)
    if select("#", ...) ~= 0 or not validCoordinate(x, 24) or not validCoordinate(y, 15)
        or not allowed(Phrases.TEMPLATES, templateKey) or not allowed(Phrases.WORDS, wordKey) then
        invalid()
    end
    return context:WithLocks({ "messages." .. userId }, function ()
        -- A repeated call can confirm its original write, but cannot replace it or reset the cooldown.
        if context.Storage:AccountExists(id) then
            local previous = context.Storage:ReadField(id, category, "message").value
            if type(previous) ~= "table" or previous.x ~= x or previous.y ~= y or previous.templateKey ~= templateKey
                or previous.wordKey ~= wordKey then
                invalid()
            end
            return previous
        end
        local now = assert(math.tointeger(context.ReceivedAtMs))
        local last = context.Storage:ReadField(userId, "messages", "lastPublishedAt").value
        if last ~= nil then
            assert(type(last) == "number")
            local remaining = last + COOLDOWN_MS - now
            if remaining > 0 then
                error({
                    code = NetError.RATE_LIMITED,
                    message = "Please wait before publishing another message.",
                    retryAfterSeconds = math.ceil(remaining / 1000),
                })
            end
        end
        local record = {
            id = id,
            userId = userId,
            mapFile = mapFile,
            x = x,
            y = y,
            templateKey = templateKey,
            wordKey = wordKey,
        }
        context.Storage:WriteBatch({
            { account = id, category = category, field = "message", value = record },
            { account = userId, category = "messages", field = "lastPublishedAt", value = now },
        })
        return record
    end)
end

return {
    Snapshot = snapshot,
    Rpc = { [NetRpc.PUBLISH] = publish },
}
