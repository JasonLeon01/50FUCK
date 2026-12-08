---@meta

---@class Source.Windows.WindowClues.Controller: Internal.UIBase.UiController
---@field ui Internal.UI.WindowClues
---@field host Source.Windows.WindowClues
---@field _onClose fun()
---@field _rows Internal.UIBase.UiCollection<Internal.UIBase.CommandRow.Controller>
local Controller = {}

---@param onClose fun()
function Controller:init(onClose) end

function Controller:open() end
function Controller:onReturn() end
