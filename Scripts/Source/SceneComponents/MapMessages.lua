local Engine = require("Engine")
local GlobalCore = require("GlobalCore")
local Logging = require("Global.Utils.Logging")
local Config = require("Source.Configs.Messages")
local Data = require("Global.Data")
local Locale = require("Source.Locale.Core")
local MapPath = require("Global.Utils.MapPath")
local Net = require("Global.Net")
local MessagePublisher = require("Source.Net.MessagePublisher")
local NetModule = require("Common.Enums.NetModule")
local NetError = require("Common.Enums.NetError")
local Guest = require("Source.Net.Guest")

local Server = GlobalCore.Server
local NetworkState = GlobalCore.ServerNetworkState
local MAX_CONNECTION_ROUND_TRIP_MS = 500
local CONNECTION_RETRY_DELAYS = { 1.0, 3.0 }
---@type fun(value: string): string
local LOC = Locale.ApplyStringLocaleFormat

---@class Source.SceneComponents.MapMessages
local MapMessages = {}

function MapMessages:init(scene)
    self._scene = scene
    self._generation = 0
    self._checkRevision = 0
    self._loadStarted = false
    self._operations = {}
    self._entries = {}
    self._map = nil
    self._mapFile = ""
    self._cancelLogin = nil
    self.networkReady = false
    self.checking = false
    self.submitting = false
end

function MapMessages:cancel()
    self._generation = self._generation + 1
    MessagePublisher.Detach(self)
    if self._cancelLogin then
        self._cancelLogin()
        self._cancelLogin = nil
    end
    self._loadStarted = false
    for _, operation in ipairs(self._operations) do
        operation:cancel()
    end
    for _, entry in pairs(self._entries) do
        entry.actor:destroy()
    end
    self._operations = {}
    self._entries = {}
    self._map = nil
    self.networkReady = false
    self.checking = false
    self.submitting = false
end

function MapMessages:track(operation)
    for index = #self._operations, 1, -1 do
        if self._operations[index]:getStatus() ~= Engine.AsyncOperation.PENDING then
            table.remove(self._operations, index)
        end
    end
    self._operations[#self._operations + 1] = operation
end

function MapMessages:isCurrent(generation)
    return self._map ~= nil and self._generation == generation and self._scene:getGameMap() == self._map
end

function MapMessages:tip(key, args)
    self._scene:addCommonTip(string.pformat(LOC(key), args or {}))
end

function MapMessages:checkConnection(onCompleted, notify)
    self._checkRevision = self._checkRevision + 1
    self.checking = true
    local generation = self._generation
    local revision = self._checkRevision
    if self._cancelLogin then
        self._cancelLogin()
        self._cancelLogin = nil
    end
    local function current()
        ---@diagnostic disable-next-line: preferred-local-alias -- Compare with the current probe after the asynchronous request.
        return self:isCurrent(generation) and self._checkRevision == revision
    end
    local function complete(ready)
        if not current() then return end
        self.networkReady = ready
        self.checking = false
        if ready then
            assert(self._map):prependBillboardLayer(Config.LAYER)
            self:loadMessages()
        elseif notify then
            self:tip("MESSAGES_NETWORK_BAD")
        end
        if onCompleted then onCompleted(ready) end
    end
    if not Net.IsEnabled() then
        complete(false)
        return
    end
    local operation = Server.CheckConnectionAsync(function (result)
        if not current() then return end
        if not result or not result.ok or result.state == NetworkState.Disconnected or not result.roundTripMs
            or result.roundTripMs > MAX_CONNECTION_ROUND_TRIP_MS then
            complete(false)
            return
        end
        self._cancelLogin = Guest.Authenticate(function (errorCode)
            complete(errorCode == nil)
        end)
    end)
    if operation == nil then
        complete(false)
    else
        self:track(operation)
    end
end

function MapMessages:checkBackgroundConnection(attempt)
    local generation = self._generation
    self:checkConnection(function (ready)
        local delay = CONNECTION_RETRY_DELAYS[attempt]
        if ready or delay == nil then return end
        local revision = self._checkRevision
        -- A transient slow first probe must not disable messages for the entire map visit.
        -- User-initiated checks supersede these retries; publishing is never retried.
        self:track(self._scene:addTimer(delay, function ()
                ---@diagnostic disable-next-line: preferred-local-alias, reject retries superseded by a newer probe
                if not self:isCurrent(generation) or self._checkRevision ~= revision then return end
                self:checkBackgroundConnection(attempt + 1)
            end, false
            ))
    end, false)
end

function MapMessages:beginMap(gameMap, mapFile)
    self:cancel()
    self._map = gameMap
    self._mapFile = MapPath.Normalise(mapFile)
    MessagePublisher.Attach(self)
    self:checkBackgroundConnection(1)
end

function MapMessages:validate(value)
    if not Class.isInstance(value, "table") then return nil end
    if value.mapFile ~= self._mapFile or not Class.isInstance(value.templateKey, "string")
        or not Class.isInstance(value.wordKey, "string") or not Config.IsAllowed(value.templateKey, value.wordKey) then
        return nil
    end
    if not math.isFinite(value.x) or not math.isFinite(value.y)
        or math.tointeger(value.x) == nil or math.tointeger(value.y) == nil then
        return nil
    end
    local size = assert(self._map):getSize()
    if value.x < 0 or value.y < 0 or value.x >= size.x or value.y >= size.y then return nil end
    return {
        templateKey = value.templateKey,
        wordKey = value.wordKey,
        mapFile = self._mapFile,
        x = assert(math.tointeger(value.x)),
        y = assert(math.tointeger(value.y)),
    }
end

function MapMessages:loadMessages()
    if self._loadStarted then return end
    self._loadStarted = true
    local generation = self._generation
    local operation = Net.GetProxy(NetModule.MESSAGES, { mapFile = self._mapFile }, function (result)
        if not self:isCurrent(generation) then return end
        if not result.ok then
            self._loadStarted = false
            self.networkReady = false
            Logging.warning("Failed to load map messages for %s: %s", self._mapFile, result.code)
            return
        end
        local entries = assert(result.proxy):GetValue("entries")
        if not Class.isInstance(entries, "table") then return end
        ---@cast entries table[]
        for index, value in ipairs(entries) do
            if index > 5 then break end
            local record = self:validate(value)
            if record and Class.isInstance(value.id, "string") then
                self:spawn(value.id, record)
            end
        end
    end)
    if operation == nil then
        self._loadStarted = false
        self.networkReady = false
    else
        self:track(operation)
    end
end

function MapMessages:spawn(id, record)
    if self._entries[id] ~= nil then return end
    local actor = assert(Data.GenActorFromClassPath(Config.BLUEPRINT, "message_" .. id))
    actor:setMapPosition(sf.Vector2f.new(record.x, record.y))
    assert(actor.billboardComp).items = {
        Engine.BillboardItem.new({
            kind = "text",
            text = Config.Format(record.templateKey, record.wordKey),
            fontSize = 12,
        }),
    }
    -- These actors belong to the map session, never to persistent actor records.
    assert(self._map):spawnTransientActor(actor, Config.LAYER)
    self._entries[id] = { actor = actor, record = record }
end

function MapMessages:refreshLocale()
    for _, entry in pairs(self._entries) do
        assert(entry.actor.billboardComp).items = {
            Engine.BillboardItem.new({
                kind = "text",
                text = Config.Format(entry.record.templateKey, entry.record.wordKey),
                fontSize = 12,
            }),
        }
    end
end

function MapMessages:submit(templateKey, wordKey, onAccepted)
    if self.submitting or self._map == nil or not Config.IsAllowed(templateKey, wordKey) then return end
    if MessagePublisher.IsPending() then
        self.submitting = true
        self:tip("MESSAGES_SENDING")
        onAccepted()
        return
    end
    self.submitting = true
    local position = self._scene:getPlayer():getMapCell()
    local record = {
        templateKey = templateKey,
        wordKey = wordKey,
        mapFile = self._mapFile,
        x = position.x,
        y = position.y,
    }
    self:checkConnection(function (ready)
        if not ready then
            self.submitting = MessagePublisher.IsPending()
            onAccepted()
            return
        end
        local requestId = ""
        for _ = 1, 8 do
            requestId = requestId .. string.format("%04x", math.random(0, 65535))
        end
        self:spawn(requestId, record)
        MessagePublisher.Publish(requestId, record)
        onAccepted()
    end, true)
end

function MapMessages:finishSubmit(requestId, value, code, retryAfterSeconds)
    local entry = self._entries[requestId]
    self._entries[requestId] = nil
    local stored = self:validate(value)
    if entry and stored
        and Class.isInstance(value.id, "string") and stored.x == entry.record.x
        and stored.y == entry.record.y and stored.templateKey == entry.record.templateKey
        and stored.wordKey == entry.record.wordKey then
        if self._entries[value.id] then
            entry.actor:destroy()
        else
            self._entries[value.id] = entry
        end
        self:tip("MESSAGES_SENT")
        return
    end
    if entry then
        entry.actor:destroy()
    end
    if code == NetError.RATE_LIMITED then
        self:tip("MESSAGES_RATE_LIMITED", { seconds = retryAfterSeconds or 1 })
    else
        self:tip("MESSAGES_FAILED")
    end
end

return class(MapMessages)
