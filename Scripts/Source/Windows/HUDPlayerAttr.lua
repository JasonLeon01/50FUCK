local Engine = require("Engine")
local GlobalCore = require("GlobalCore")
local EventKey = require("Enums.EventKey")
local MotaEventKey = require("Enums.MotaEventKey")
local Data = require("Source.Data")
local Locale = require("Source.Locale.Core")
local History = require("Source.Tower.History")
local Ui = require("Internal.UIBase.Ui")
local View = require("Internal.UI.PlayerAttrHUD")

---@type fun(value: string): string
local LOC = Locale.ApplyStringLocaleFormat
local Input = Engine.Input
local slots = {
    "EnemyBook", "DialogueBook", "Teleport", "Cross", "HolyWater", "BreakWall", "Bomb", "CentreFly", "DownFly", "UpFly",
    "Dagger", "BreakLava", "YellowMaster", "ClearWall", "UnluckyCoin"
}
---@type table<string, table<integer, string[]?>>
local equipment = {
    Sword = { [1] = { "TOWER_SWORD", "104-01Weapon" }, [2] = { "TOWER_SILVER_SWORD", "104-02Weapon" },
        [3] = { "TOWER_KNIGHT_SWORD", "104-03Weapon" }, [4] = { "TOWER_HOLY_SWORD", "104-04Weapon" },
        [5] = { "TOWER_SACRED_SWORD", "104-05Weapon" } },
    Shield = { [1] = { "TOWER_SHIELD", "104-09Shield" }, [2] = { "TOWER_SILVER_SHIELD", "104-10Shield" },
        [3] = { "TOWER_KNIGHT_SHIELD", "104-11Shield" }, [4] = { "TOWER_HOLY_SHIELD", "104-12Shield" },
        [5] = { "TOWER_SACRED_SHIELD", "104-13Shield" } }
}
local keys = { "KEY_R", "KEY_B", "KEY_Y" }
---@class Source.Windows.PlayerAttrHUD.Controller
local Controller = {}
Controller.refreshEvents = { EventKey.LocaleChanged, MotaEventKey.AbilitySystemChanged, MotaEventKey.PlayerChanged }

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
    local id = assert(slots[index])
    if not self:getPlayer():hasItem(id) then
        return
    end
    if self._selected == index then
        self._selected = nil
        if id == "EnemyBook" then
            self._callbacks.enemyBook()
        elseif id == "DialogueBook" then
            self._callbacks.clues()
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
    self.ui.controls.Inspect:setVisible(false)
    self.ui.controls.OpenMenu:setCanReceiveFocus(false)
    self.ui.controls.OpenMenu:addClickCallback(self._openMenu)
    for name, callback in pairs({
        Shop = self._callbacks.shopRecords,
        Save = self._callbacks.save,
        Load = self._callbacks.load
    }) do
        local button = self.ui.controls[name]
        button:setCanReceiveFocus(false)
        button:addClickCallback(callback)
    end
    for i in ipairs(slots) do
        local button = assert(self.ui.controls["Slot" .. i])
        ---@cast button Engine.Button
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
    local floor = assert(math.tointeger(self._inst:getVariable("V2")))
    if self._floor ~= floor then
        self._floor = floor
        self._selected = nil
        self.marking = false
        self.ui.controls.Inspect:setVisible(false)
        self.ui.controls.InspectCell:setVisible(false)
    end
    self:setText("Floor", string.format(LOC("TOWER_FLOOR"), floor))
    self:setText("Failures", string.format(LOC("TOWER_FAILURE"), History.Failures()))
    for _, key in ipairs({ "HP", "ATK", "DEF", "GOLD" }) do
        self:setText(key, tostring(player.attributes[key]))
    end
    for i, name in ipairs({ "Sword", "Shield" }) do
        local entry = equipment[name][assert(math.tointeger(self._inst:getVariable("V" .. (190 + i))))]
        local icon = self.ui.controls[name .. "Icon"]
        ---@cast icon Engine.Image
        self:setText(name, entry and LOC(assert(entry[1])) or "")
        icon:setVisible(entry ~= nil)
        if entry then
            icon:setTexture(GlobalCore.TextureManager.load("/Game/Assets/Icons/Tower/" .. entry[2] .. ".png"), false)
        end
    end
    local count = 0
    for j, key in ipairs(keys) do
        for _ = 1, math.min(56 - count, player:getItemCount(key)) do
            count = count + 1
            local icon = assert(self.ui.controls["Key" .. count])
            ---@cast icon Engine.Image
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
    local item = self._selected and Data.GetGeneralItemData(assert(slots[self._selected]))
    self.ui.controls.Selection:setVisible(item ~= nil)
    self:setText("ItemName", item and LOC(item.name) or "")
    local description = item and LOC(item.desc) or ""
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
        local marker = assert(self.ui.controls["Marker" .. i])
        ---@cast marker Engine.Image
        marker:setVisible(markers[i] ~= nil)
    end
    self.view:reflow()
    if item then
        self.ui.controls.Selection:setPosition(self.ui.controls["Slot" .. self._selected]:getPosition())
    end
    for i, marker in ipairs(markers) do
        self.ui.controls["Marker" .. i]:setPosition(sf.Vector2f.new(32 * marker[1], 32 * marker[2]))
    end
    self.ui.controls.Mark:setTextureRect(sf.IntRect.new(0, self.marking and 24 or 0, 38, 24))
end

function Controller:inspectEnemy()
    local mouse = Input.isMouseButtonTriggered(sf.Mouse.Button.Middle, false)
    local touch = Input.isTouchLongPressed(false)
    if not mouse and not touch then
        if Input.isMouseButtonTriggered(sf.Mouse.Button.Left, false) or Input.isTouchTap(false) then
            self.ui.controls.Inspect:setVisible(false)
            self.ui.controls.InspectCell:setVisible(false)
        end
        return false
    end
    if mouse then
        Input.isMouseButtonTriggered(sf.Mouse.Button.Middle, true)
    else
        Input.isTouchLongPressed(true)
    end
    local point = mouse and Input.getMousePosition() or Input.getTouchLongPressPosition()
    local unit = GlobalCore.Display.getScale() * 32
    local x, y = math.floor(point.x / unit), math.floor(point.y / unit)
    self._selected = nil
    self:refresh()
    local Enemy = require("Source.MapActors.Enemy")
    local Inspection = require("Source.Tower.Inspection")
    local Damage = require("Source.MapActors.EnemyDamageText")
    local player = self:getPlayer()

    self.ui.controls.Inspect:setVisible(false)
    self.ui.controls.InspectCell:setVisible(false)
    local map = assert(player:getMap())
    ---@cast map GameMap
    for _, actor in ipairs(map:getAllActors()) do
        if Class.isInstance(actor, Enemy) and actor:getVisible() then
            ---@cast actor Source.MapActors.TowerEnemy
            local pos = actor:getMapPosition()
            if pos.x == x and pos.y == y and actor.page and actor.page.texture ~= "" and not actor.page.decoration then
                local values = Inspection.Values(actor, player)
                local labels = { "HP", "ATK", "DEF", "GOLD", "TOWER_DAMAGE", "TOWER_CRITICAL" }
                values[3] = actor.attributes.DEF
                values[5], values[6] = values[6], values[5] == "0" and "" or values[5]
                self:setText("InfoName", LOC(actor.attributes.name))
                local types = {}
                for _, id in ipairs(table.orderedStringKeys(actor.attributes.special)) do
                    types[#types + 1] = LOC(Data.GetGeneralSpecialData(id).name)
                end
                self:setText("InfoType", #types > 0 and table.concat(types, " ") or LOC("TOWER_NORMAL"))
                for i, key in ipairs(labels) do
                    self:setText("InfoLabel" .. (i - 1), LOC(key))
                    self:setText("InfoValue" .. (i - 1), tostring(values[i]))
                end
                self.ui.controls.InfoValue4:setColour(
                    Damage.GetDamageColor(math.tointeger(values[5]), player.attributes.HP)
                )
                self.ui.controls.Inspect:setVisible(true)
                self.ui.controls.InspectCell:setVisible(true)
                self.view:reflow()
                local left, top = x * 32 + 16, y * 32 + 32
                self.ui.controls.Inspect:setPosition(
                    sf.Vector2f.new(left + 136 <= 640 and left or left - 136, top + 168 <= 480 and top or top - 200)
                )
                self.ui.controls.InspectCell:setPosition(sf.Vector2f.new(x * 32, y * 32))
                return true
            end
        end
    end
    return true
end

function Controller:setCountdown(seconds)
    self.ui.controls.Status:setVisible(seconds == nil)
    self.ui.controls.Countdown:setVisible(seconds ~= nil)
    if seconds then
        local shown = math.max(0, math.ceil(seconds))
        if shown ~= self._seconds then
            self._seconds = shown
            self:setText("Countdown", string.format(LOC("TOWER_TIME"), 0, shown))
            self.view:reflow()
        end
    end
end

function Controller:updateMarkers()
    if Input.getKeyPressed(sf.Keyboard.Key.M, true) then
        self.marking = true
        self:refresh()
    end
    if not self.marking then
        return self:inspectEnemy()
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
