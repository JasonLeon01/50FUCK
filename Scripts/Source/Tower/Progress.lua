local History = require("Source.Tower.History")
local Engine = require("Engine")
local GlobalCore = require("GlobalCore")
local Motion = require("Source.Tower.Motion")
local Settlement = require("Source.Tower.Settlement")

local Input = Engine.Input
local Progress = {}

function Progress.Enter(scene, file)
    scene.towerAscent = nil
    scene.towerOwner = nil
    scene.towerMoveLock = nil
    scene.towerTransfer = nil
    scene.towerDefeat = nil
    scene.towerCountdown = nil
    scene.towerElapsed = 0
    scene.towerEnding = nil
    local floor = tonumber(file:match("Floor(%d+)"))
    scene.towerOpening = floor == nil
    scene.player.route = nil
    scene.player:setCollisionEnabled(true)
    scene.player:setVisible(not scene.towerOpening)
    scene.player:setForbiddenMoving(scene.towerOpening)
    scene.player:setMoveEnabled(not scene.towerOpening)
    scene._playerHUD:setCountdown(nil)
    scene._playerHUD:setVisible(not scene.towerOpening)
    scene.inst:setVariable("V2", floor or 0)
    if floor == 1 then
        scene.inst:recordTelepoint(file, sf.Vector2u.new(12, 12), "E01")
    end
end

local function enteredOne()
    return Input.getKeyPressed(sf.Keyboard.Key.Num1, true) or Input.getKeyPressed(sf.Keyboard.Key.Numpad1, true)
        or Input.isAnyJoystickButtonTriggered(Engine.JoystickButton.getA(), true) or Input.isTouchTap(true)
        or Input.isMouseButtonTriggered(sf.Mouse.Button.Left, true)
end

function Progress.Update(scene, delta)
    if scene.towerEnding then
        if Settlement.Update(scene, scene.towerEnding) then
            local Title = require("Source.Scenes.SceneTitle")
            GlobalCore.ScreenEffects.clearScreenTone(0)
            GlobalCore.SceneManager.setScene(Title.new())
        end
        return
    end
    scene.inst:setVariable("TowerPlaySeconds", (scene.inst:getVariable("TowerPlaySeconds") or 0) + delta)
    scene.towerElapsed = scene.towerElapsed + delta
    require("Source.Tower.EventGraphic").UpdateFlash(scene.player, delta)
    if scene.player.route then
        scene.player:setForbiddenMoving(true)
        Motion.Update(scene.player, delta)
        if not scene.player.route and not scene.towerOwner then
            scene.player:setForbiddenMoving(false)
        end
    end
    if scene.towerCountdown then
        scene.towerCountdown = scene.towerCountdown - delta
        scene._playerHUD:setCountdown(scene.towerCountdown)
        scene._playerHUD:setVisible(true)
        if enteredOne() then
            scene.towerCountdown = nil
            scene.inst:setVariable("OpeningStage", 1)
            scene.inst:setVariable("S33", 1)
            scene.towerTransfer = { "Floor01", 12, 12 }
        elseif scene.towerCountdown <= 0 then
            scene.towerCountdown = nil
            scene._playerHUD:setVisible(false)
            GlobalCore.ScreenEffects.flashScreen(sf.Color.White, 0.5)
            scene.towerDefeat = true
        end
    end
    if scene.towerDefeat then
        local p = scene.player.attributes
        local victory = Settlement.IsVictory(scene)
        if not victory then
            History.RecordFailure()
        end
        scene:playBgm("/Game/Assets/Musics/关羽之歌.ogg", Engine.MusicFilter.new({ volume = 80, pitch = 1.0 }))
        scene.inst:setVariable("Score", math.max(0, p.HP * 10 + p.EXP * 5 + p.GOLD * 5 + p.ATK + p.DEF))
        scene.player:setForbiddenMoving(true)
        scene._playerHUD:setVisible(false)
        GlobalCore.ScreenEffects.changeScreenTone(-51, -51, -51, 255, 1.0)
        scene.towerEnding = Settlement.Begin(scene, victory)
        return
    end
    if scene.towerTransfer then
        local t = scene.towerTransfer
        scene.towerTransfer = nil
        scene:gotoMapAndPos(t[1] .. ".json", sf.Vector2i.new(t[2], t[3]), true)
        if type(t[4]) == "table" then
            scene.inst:setVariable("S22", 1)
            scene.player:setForbiddenMoving(true)
            scene:addTimer(t[4].delay, function ()
                GlobalCore.ScreenEffects.clearScreenTone(t[4].fade)
                scene:addTimer(t[4].hold, function () scene.player:setForbiddenMoving(false) end)
            end)
        elseif t[4] then
            scene.player:setForbiddenMoving(true)
            scene:addTimer(1, function ()
                GlobalCore.ScreenEffects.clearScreenTone(0.75)
                scene.player:setForbiddenMoving(false)
            end)
        end
    end
end

return Progress
