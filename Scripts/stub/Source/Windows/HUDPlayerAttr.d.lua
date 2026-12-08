---@meta

---@class Source.Windows.PlayerAttrHUD.Controller: Internal.UIBase.UiController
---@field host          Source.Windows.PlayerAttrHUD
---@field ui            Internal.UI.PlayerAttrHUD
---@field _inst         Source.GameInstance.GameInstance
---@field _callbacks    table<string, fun(): boolean>
---@field _selected     integer?
---@field marking       boolean?
---@field _floor        integer?
---@field _seconds      integer?
---@field refreshEvents string[]
local Controller = {}

---@param inst      Source.GameInstance.GameInstance
---@param openMenu  function
---@param callbacks table<string, fun(): boolean>
function Controller:init(inst, openMenu, callbacks) end

---@param inst Source.GameInstance.GameInstance
function Controller:setInstance(inst) end

---@return Source.MapActors.Player.Player
function Controller:getPlayer() end

---@param index integer
function Controller:selectItem(index) end

function Controller:bind() end
function Controller:refresh() end

---@param seconds number?
function Controller:setCountdown(seconds) end

---@return boolean
function Controller:updateMarkers() end

---@return boolean
function Controller:inspectEnemy() end
