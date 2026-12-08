local Enemy = require("Source.MapActors.Enemy")
local Events = require("Source.Tower.Events")

local TowerEnemy = {}
Events.Install(TowerEnemy, Enemy)
return class(TowerEnemy, Enemy)
