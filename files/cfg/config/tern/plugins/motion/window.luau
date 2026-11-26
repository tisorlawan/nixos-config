--!strict

-- "Toggle animations" (Alt+M) sets every animation setting to its still value, after keeping
-- the current values in tern.kv. Running it again restores those values. Tern has no single
-- reduce-motion setting and ignores the system's, so each effect is listed here. Settings
-- are shared by every window, and so is tern.kv, so the toggle applies to all windows.

-- Each animation setting, and its value without motion.
local STILL: { [string]: any } = {
	["cursor.trail"] = "off",
	["cursor.pulse"] = "off",
	["cursor.glide"] = 0,
	["cursor.smooth_blink"] = false,
	crt_power_off = false,
	bell_ripple = false,
	smooth_scroll = false,
	overscroll = false,
}

-- The kv key holding the values from before animations were turned off; absent while they are on.
local SAVED_KEY = "saved"

tern.command({
	id = "toggle",
	title = "Toggle animations",
	icon = "sparkles",
	keys = { "alt+m" },
	run = function(cx: WindowCx)
		local saved = tern.kv.get(SAVED_KEY)

		if saved ~= nil then
			cx.settings:set_many(saved)
			tern.kv.set(SAVED_KEY, nil)
			cx:toast("info", "Animations on")

			return
		end

		local current: { [string]: any } = {}
		for key in STILL do
			current[key] = cx.settings:get(key)
		end

		tern.kv.set(SAVED_KEY, current)
		cx.settings:set_many(STILL)
		cx:toast("info", "Animations off", "Alt+M turns them back on")
	end,
})
