local Engine = require("Engine")
local GlobalCore = require("GlobalCore")
local EventKey = require("Enums.EventKey")
local Data = require("Source.Data")
local Locale = require("Source.Locale.Core")
local History = require("Source.Tower.History")
local Ui = require("Internal.UIBase.Ui")
local View = require("Internal.UI.PlayerAttrHUD")

local Input = Engine.Input
local slots = {
    "EnemyBook", "DialogueBook", "Teleport", "Cross", "HolyWater", "BreakWall", "Bomb", "CentreFly",
    "DownFly", "UpFly", "Dagger", "BreakLava", "YellowMaster", "ClearWall", "UnluckyCoin"
}
local keys = { "KEY_R", "KEY_B", "KEY_Y" }
---@class Source.Windows.PlayerAttrHUD.Controller
local Controller = {}
Controller.refreshEvents = { EventKey.LocaleChanged, EventKey.AbilitySystemChanged, EventKey.PlayerChanged }

function Controller:init(inst, openMenu, callbacks)
    self._inst = inst
    self._openMenu = openMenu
    self._callbacks = callbacks
end

function Controller:setInstance(inst)
    self._inst = inst
    self._selected = nil
    self:refresh()
end

function Controller:getPlayer()
    return self._inst:getPlayer()
end

function Controller:selectItem(index)
    local id = slots[index]
    if not self:getPlayer():hasItem(id) then
        return
    end
    if self._selected == index then
        self._selected = nil
        if id == "EnemyBook" then
            self._callbacks.enemyBook()
        elseif id == "Teleport" then
            self._callbacks.floorTeleporter()
        elseif Data.GetGeneralItemData(id).usable then
            self:getPlayer():activateItem(id)
        end
    else
        self._selected = index
    end
    self:refresh()
end

function Controller:bind()
    for name, callback in pairs({ Shop = self._callbacks.shopRecords, Save = self._callbacks.save, Load = self._callbacks.load }) do
        local button = self.ui.controls[name]
        button:setCanReceiveFocus(false)
        button:addClickCallback(callback)
    end
    for i in ipairs(slots) do
        local button = self.ui.controls["Slot" .. i]
        button:setCanReceiveFocus(false)
        button:addClickCallback(self:bindCallback(function (controller)
            controller:selectItem(i)
        end))
    end
    self.ui.controls.Mark:setCanReceiveFocus(false)
    self.ui.controls.Mark:addClickCallback(self:bindCallback(function (controller)
        controller.marking = not controller.marking
        controller:refresh()
    end))
end

function Controller:refresh()
    local player = self:getPlayer()
    local floor = self._inst:getVariable("V2")
    self:setText("Floor", string.format(Locale.LOC("TOWER_FLOOR"), floor))
    self:setText("Failures", string.format(Locale.LOC("TOWER_FAILURE"), History.Failures()))
    for _, key in ipairs({ "HP", "ATK", "DEF", "GOLD" }) do
        self:setText(key, tostring(player.attributes[key]))
    end
    for i, name in ipairs({ "Sword", "Shield" }) do
        local owned = self._inst:getVariable("V" .. (190 + i)) > 0
        self:setText(name, owned and Locale.LOC("TOWER_" .. string.upper(name)) or "")
        self.ui.controls[name .. "Icon"]:setVisible(owned)
    end
    local count = 0
    for j, key in ipairs(keys) do
        for _ = 1, math.min(56 - count, player:getItemCount(key)) do
            count = count + 1
            local icon = self.ui.controls["Key" .. count]
            icon:setVisible(true)
            icon:setTextureRect(sf.IntRect.new((3 - j) * 16, 0, 16, 16))
        end
    end
    for i = count + 1, 56 do
        self.ui.controls["Key" .. i]:setVisible(false)
    end
    for i, id in ipairs(slots) do
        local n = player:getItemCount(id)
        self.ui.controls["Slot" .. i]:setVisible(n > 0)
        self:setText("Count" .. i, n > 1 and tostring(n) or "")
    end
    local item = self._selected and Data.GetGeneralItemData(slots[self._selected])
    self.ui.controls.Selection:setVisible(item ~= nil)
    if item then
        self.ui.controls.Selection:setPosition(self.ui.controls["Slot" .. self._selected]:getPosition())
    end
    self:setText("ItemName", item and Locale.LOC(item.name) or "")
    local description = item and Locale.LOC(item.desc) or ""
    local lines = {}
    local chars = {}
    for _, code in utf8.codes(description) do
        chars[#chars + 1] = utf8.char(code)
        if #chars == 7 then
            lines[#lines + 1] = table.concat(chars)
            chars = {}
            if #lines == 4 then
                break
            end
        end
    end
    lines[#lines + 1] = table.concat(chars)
    self:setText("ItemDetail", table.concat(lines, "\n"))
    local markers = History.Markers(floor)
    for i = 1, 10 do
        local marker = self.ui.controls["Marker" .. i]
        marker:setVisible(markers[i] ~= nil)
        if markers[i] then
            marker:setPosition(sf.Vector2f.new(32 * markers[i][1], 32 * markers[i][2]))
        end
    end
    self.ui.controls.Mark:setTextureRect(sf.IntRect.new(0, self.marking and 24 or 0, 38, 24))
end

function Controller:setCountdown(seconds)
    self.ui.controls.Status:setVisible(seconds == nil)
    self.ui.controls.Countdown:setVisible(seconds ~= nil)
    if seconds then
        self:setText("Countdown", string.format(Locale.LOC("TOWER_TIME"), 0, math.max(0, math.ceil(seconds))))
    end
end

function Controller:updateMarkers()
    if Input.getKeyPressed(sf.Keyboard.Key.M, true) then
        self.marking = true
        self:refresh()
    end
    if not self.marking then
        return false
    end
    if Input.isMouseButtonTriggered(sf.Mouse.Button.Right, true) or Input.isActionTriggered(Input.getCancelKeys(), true) then
        self.marking = false
        self:refresh()
        return true
    end
    local point
    if Input.isMouseButtonTriggered(sf.Mouse.Button.Left, false) then
        point = Input.getMousePosition()
    elseif Input.isTouchTap(false) then
        point = Input.getTouchTapPosition()
    end
    if point then
        local tile = GlobalCore.Display.getScale() * 32
        local x, y = math.floor(point.x / tile), math.floor(point.y / tile)
        if x >= 6 and x <= 18 and y >= 1 and y <= 13 then
            History.Toggle(self._inst:getVariable("V2"), x, y)
            self:refresh()
        end
    end
    return true
end

return Ui.DefineWindow(View, Controller, Engine.Canvas)
