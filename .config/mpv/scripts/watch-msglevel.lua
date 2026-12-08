package.path = mp.command_native({"expand-path", "~~/script-libs/?.lua;"})..package.path

local mp = require 'mp'
local inspect = require('inspect')

mp.observe_property(
	"msg-level",
	"string",
	function(_, v)
		mp.msg.warn("msg-level is now: " .. v)
	end
)
