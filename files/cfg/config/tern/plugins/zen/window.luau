--!strict

-- Zen mode hides the tab bar and shrinks the outer padding to a thin gap: 2 px around the
-- panes plus 2 px inside each pane, so 4 px at the window edge and between split panes.
-- The terminal's own padding (padding_x, padding_y) stays.
--
-- Zen follows the shown session's tabs: on with one tab, off with more. Alt+B toggles it by
-- hand, and the choice lasts until the session changes or its tab count crosses between one
-- and more than one. Each window runs its own copy of this file, so each window decides alone.

local ZEN_CSS = [[
#tabbar { display: none !important; }
#panel { top: 0 !important; left: 0 !important; right: 0 !important; bottom: 0 !important; }
.tn-stage { top: 2px !important; left: 2px !important; right: 2px !important; bottom: 2px !important; }
.tn-pane { padding: 2px !important; }
]]

local on = false

-- The session and tab state that zen last followed, such as "12:single" or "12:many".
local followed: string? = nil

local function set_zen(value: boolean)
	on = value
	tern.css("zen", if on then ZEN_CSS else "")
end

local function follow_tabs(cx)
	-- cx.session:tabs() lists the tabs of every session in the window.
	local session = cx.sessions:current().id
	local count = 0

	for _, tab in cx.session:tabs() do
		if tab.session == session then
			count += 1
		end
	end

	local single = count == 1
	local state = `{session}:{if single then "single" else "many"}`

	if state ~= followed then
		followed = state
		set_zen(single)
	end
end

tern.on("window_start", follow_tabs)
tern.on("tab_created", function(_ev, cx)
	follow_tabs(cx)
end)
tern.on("tab_closed", function(_ev, cx)
	follow_tabs(cx)
end)

-- A tab or session switch moves the focus.
tern.on("focus", function(_ev, cx)
	follow_tabs(cx)
end)

-- window_start runs once per window, so after a plugin reload follow the tabs from a timer.
tern.timer(0, follow_tabs)

tern.command({
	id = "toggle",
	title = "Toggle zen mode",
	icon = "eye",
	run = function(_cx)
		set_zen(not on)
	end,
})
