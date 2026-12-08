local ConditionalActor = require("Source.MapActors.ConditionalActor")
local Events = require("Source.Tower.Events")

local TowerEvent = {}
Events.Install(TowerEvent, ConditionalActor)
return class(TowerEvent, ConditionalActor)
