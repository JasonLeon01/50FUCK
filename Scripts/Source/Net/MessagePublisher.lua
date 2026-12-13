local Engine = require("Engine")
local Net = require("Global.Net")
local NetModule = require("Common.Enums.NetModule")
local NetRpc = require("Common.Enums.NetRpc")
local NetError = require("Common.Enums.NetError")
local Guest = require("Source.Net.Guest")

local MessagePublisher = {}
local remote = Net.DefineModule(NetModule.MESSAGES)
---@type Source.Net.MessagePublisher.Pending | nil
local pending
---@type Source.SceneComponents.MapMessages | nil
local active
local generation = 0

function MessagePublisher.Attach(messages)
    generation = generation + 1
    active = messages
    messages.submitting = pending ~= nil
end

function MessagePublisher.Detach(messages)
    if active == messages then
        active = nil
    end
end

function MessagePublisher.IsPending()
    return pending ~= nil
end

---@param attempt            Source.Net.MessagePublisher.Pending
---@param record             any
---@param code?              string
---@param retryAfterSeconds? integer
local function finish(attempt, record, code, retryAfterSeconds)
    if pending ~= attempt then return end
    pending = nil
    if attempt.recovery then attempt.recovery:cancel() end
    if active ~= nil then
        active.submitting = false
        if generation == attempt.generation then
            active:finishSubmit(attempt.requestId, record, code, retryAfterSeconds)
        end
    end
end

-- An interrupted RPC may already have committed. Only read the exact guest-scoped receipt.
---@param attempt Source.Net.MessagePublisher.Pending
local function reconcile(attempt)
    if attempt.reading or perfCounter() < attempt.nextReadAt then
        return
    end
    attempt.reading = true
    Guest.Authenticate(function (errorCode)
        if pending ~= attempt then return end
        if errorCode ~= nil then
            attempt.reading = false
            if errorCode == NetError.AUTHENTICATION_FAILED or errorCode == NetError.DISABLED then
                finish(attempt, nil, errorCode)
            else
                attempt.nextReadAt = perfCounter() + 3
            end
            return
        end
        local operation = Net.GetProxy(
            NetModule.MESSAGES,
            {
                mapFile = attempt.mapFile,
                requestId = attempt.requestId,
            },
            function (result)
                attempt.reading = false
                if result.ok then
                    local proxy = assert(result.proxy)
                    finish(attempt, proxy:GetValue("value"))
                elseif result.code == NetError.INVALID_ARGUMENT or result.code == NetError.AUTHENTICATION_FAILED then
                    finish(attempt, nil, result.code)
                else
                    attempt.nextReadAt = perfCounter() + (result.retryAfterSeconds or 3)
                end
            end
        )
        if operation == nil then
            finish(attempt, nil, NetError.DISABLED)
        end
    end)
end

function MessagePublisher.Publish(requestId, record)
    assert(not pending and active)
    local attempt = {
        requestId = requestId,
        mapFile = record.mapFile,
        generation = generation,
        reading = false,
        nextReadAt = 0,
    }
    ---@cast attempt Source.Net.MessagePublisher.Pending
    pending = attempt
    local operation = remote.CallAsync(NetRpc.PUBLISH, function (result)
        if result.ok then
            finish(attempt, result.values and result.values[1])
        elseif result.code == NetError.TIMEOUT or result.code == NetError.CONNECTION_FAILED
            or result.code == NetError.SERVER_FAILURE or result.code == NetError.INVALID_RESPONSE
            or result.code == NetError.STORAGE_FAILURE then
            -- Disconnect notification invalidates Guest after the terminal RPC callback.
            attempt.recovery = Engine.AsyncOperation.new(function ()
                reconcile(attempt)
            end)
        else
            finish(attempt, nil, result.code, result.retryAfterSeconds)
        end
    end, requestId, record.mapFile, record.x, record.y, record.templateKey, record.wordKey
    )
    if operation == nil then
        finish(attempt, nil, NetError.DISABLED)
    end
end

return MessagePublisher
