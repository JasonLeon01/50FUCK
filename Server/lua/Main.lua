local Net = require("Framework.Net")
local NetModule = require("Common.Enums.NetModule")
local Guest = require("Guest")
local Messages = require("Messages")

Net.RegisterModule(NetModule.GUEST, Guest)
Net.RegisterModule(NetModule.MESSAGES, Messages)
