---@meta

---@class Source.Windows.WindowPlayerName.Controller: Internal.UIBase.UiController
---@field host                                   Source.Windows.WindowPlayerName
---@field _player                                Source.MapActors.Player.Player
---@field _onClose                               fun(result: string|boolean)
---@field _forScore                              boolean?
---@field ui                                     Internal.UI.WindowPlayerName
---@field _errorKey                              string
---@field _confirmColour                         sf.Color
---@field _confirmLabelColour                    sf.Color
---@field private _DISABLED_CONFIRM_COLOUR       sf.Color
---@field private _DISABLED_CONFIRM_LABEL_COLOUR sf.Color
local Controller = {}

---@param player  Source.MapActors.Player.Player
---@param onClose fun(result: string|boolean)
function Controller:init(player, onClose) end

---@return Source.MapActors.Player.Player
function Controller:getPlayer() end

---@param player Source.MapActors.Player.Player
function Controller:setPlayer(player) end

---@brief Start a fresh draft with an initially inactive text editor.
---@param forScore? boolean
function Controller:open(forScore) end

--- Immediately dismiss the window without invoking its completion callback.
function Controller:dismiss() end

---@brief Discard input editing state and finish the closing animation before notifying the owner.
---@param result string|boolean
function Controller:close(result) end

function Controller:onReturn() end

---@brief Score signatures may be empty and never rename the player.
function Controller:confirm() end

---@param kwargs Engine.UiInputEventArguments
function Controller:onKeyDown(kwargs) end

---@param kwargs Engine.UiInputEventArguments
---@return boolean
function Controller:onMouseButtonDown(kwargs) end

---@return Engine.FunctionalBase[]
function Controller:getFocusControls() end

function Controller:refreshLocale() end

function Controller:dispose() end

---@param text string
---@return boolean
function Controller:validateDraft(text) end

---@brief Close without changing the player name.
function Controller:cancel() end

function Controller:bind() end

function Controller:refresh() end

---@param key string
function Controller:setError(key) end

---@param enabled boolean
function Controller:setConfirmEnabled(enabled) end

---@param delta integer
function Controller:moveFocus(delta) end

---@brief Gamepad A begins editing, or confirms a score signature when Confirm has focus.
---@param control Engine.FunctionalBase
function Controller:handleKeyDown(control) end

---@param text string
function Controller:setDraft(text) end

function Controller:beginEditing() end

---@return string
function Controller:finishEditing() end

function Controller:cancelEditing() end

---@param key string | nil
function Controller:refreshError(key) end
