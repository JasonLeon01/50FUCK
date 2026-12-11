local Teleporter = require("Source.MapActors.Teleporter")
local Events = require("Source.Tower.Events")

-- Both first-ascent pages must finish their trial before using the native stairs.
local TrialStair = {}
Events.Install(TrialStair, Teleporter)
function TrialStair:goUpstairs()
    Events.Begin(self)
end

function TrialStair:queueAscent()
    self:getMap():getScene().towerAscent = self
end

return class(TrialStair, Teleporter)
