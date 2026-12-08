local GlobalCore = require("GlobalCore")
local GameSystem = require("Source.System")
local CommandRow = require("Internal.UIBase.CommandRow.Controller")
local Ui = require("Internal.UIBase.Ui")
local WindowSelectable = require("Internal.UIBase.WindowSelectable")
local View = require("Internal.UI.WindowClues")

---@class Source.Windows.WindowClues.Controller
local Controller = {}
Controller.windowOptions = { returnButton = true, hidden = true, list = "MenuList", scroll = "MenuScrollBox" }

function Controller:init(onClose)
    self._onClose = onClose
    self._rows = self:createCollection(self.ui.controls.MenuList, CommandRow)
    for _, key in ipairs({ "TOWER_PREV", "TOWER_NEXT" }) do
        self._rows:add({
            localeKey = key,
            callback = function ()
                -- Both directions are out of range until a marked clue exists.
                GlobalCore.AudioManager.playSound(GameSystem.GetBuzzerSE())
            end
        }, sf.Vector2u.new(304, 32))
    end
    self._rows:layout()
end

function Controller:open()
    self.host:resetSelection()
    self.host:showWithAnimation("FadeIn", function ()
        self.host:setActive(true)
        self.host:requestKeyboardFocus()
    end)
end

function Controller:onReturn()
    self.host:setActive(false)
    self.host:hideWithAnimation("FadeOut", self._onClose)
end

return Ui.DefineWindow(View, Controller, WindowSelectable)
