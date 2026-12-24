local History = require("Source.Tower.History")

-- The portal uses these exact ending names and ranks higher scores first.
---@type table<string, fun(scene: Source.Scenes.SceneMap.SceneMap): integer>
local boards = {
    ["生命榜"] = function (scene)
        return scene:getPlayer().attributes.HP
    end,
    ["被坑死次数最少榜"] = function ()
        return -assert(math.tointeger(History.Failures()))
    end,
    ["被坑死次数最多榜"] = function ()
        return assert(math.tointeger(History.Failures()))
    end,
}

return boards
