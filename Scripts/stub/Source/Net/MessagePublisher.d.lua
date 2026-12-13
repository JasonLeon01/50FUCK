---@meta Source.Net.MessagePublisher

---@class Source.Net.MessagePublisher.Pending
---@field requestId  string
---@field mapFile    string
---@field generation integer
---@field recovery   Engine.AsyncOperation | nil
---@field reading    boolean
---@field nextReadAt number

local MessagePublisher = {}

---@param messages Source.SceneComponents.MapMessages
function MessagePublisher.Attach(messages) end

---@param messages Source.SceneComponents.MapMessages
function MessagePublisher.Detach(messages) end

---@return boolean
function MessagePublisher.IsPending() end

---@param requestId string
---@param record    Source.SceneComponents.MessageRecord
function MessagePublisher.Publish(requestId, record) end

return MessagePublisher
