--!strict
-- The window half: reads Tern's tabs, panes and agents, keeps the list's
-- rows current and carries out what is clicked in it.

local model = require("./model")

local MOUNT = "list"
-- `sidebar.column` (stencil-hq/tern#524) replaces the native list by itself:
-- once Tern ships it, name it here and delete hide-native.css.
local SLOT = "sidebar.panel"
-- Renames, reorders, seen alerts and host states have no event; this look
-- finds them, and moves the clocks.
local LOOK_MS = 1000
-- Tern hands its events over when something wakes the plugins, and showing
-- another tab by key wakes nothing: this timer does, so the list follows at once.
local BEAT_MS = 100
-- Tern takes the list down for good, and says nothing, when drawing it takes this
-- long. That counts time the computer slept or stalled, however short the list.
local DRAW_S = 0.05

-- A text of locales/ in Tern's language, or in English.
local t = tern.i18n.t

local HOME = tern.getenv(if tern.runtime.os == "windows" then "USERPROFILE" else "HOME")

-- Goes on from what the plugin knew before a reload.
local memory = model.restore(tern.kv.get("memory"), tern.now(), os.time())
local folded: { [string]: boolean } = tern.kv.get("folded") or {}
-- The options set away from how they start, and how often the command asked
-- for their menu, which the list opens.
local changed: { [string]: boolean } = tern.kv.get("options") or {}
local asked = 0
-- Whether the list is in the sidebar, and the timer that keeps it current.
local mounted = false
local timer: TimerHandle? = nil
local beats = 0
-- Looks left until the list goes up again, once Tern may have taken it down, and
-- how many there will be the next time: more each time, for a slow computer.
local back: number? = nil
local pause = 1
-- The rows last sent, as JSON: an unchanged list sends nothing.
local sent = ""

local function snapshot(cx: WindowCx): any
	local tabs = cx.session:tabs()
	local layouts = {}
	for _, tab in tabs do
		layouts[tab.id] = cx.session:layout(tab.id)
	end
	return {
		now = tern.now(),
		home = HOME,
		sessions = cx.session:sessions(),
		tabs = tabs,
		panes = cx.session:panes(),
		agents = cx.agents:list(),
		layouts = layouts,
		hosts = cx.hosts:list(),
	}
end

-- What the list draws.
local function contents(cx: WindowCx): any
	local snap = snapshot(cx)
	model.observe(memory, snap)
	local states = model.options(changed)
	local parts = {}
	for i, part in model.PARTS do
		parts[i] = { id = part, label = t("part." .. part) }
	end
	local options = {}
	for i, option in model.OPTIONS do
		options[i] = {
			id = i,
			part = option.part,
			label = if option.text then t("option." .. option.text) else t("part." .. option.part),
			whole = option.text == nil or nil,
			on = states[option.key],
		}
	end
	local rows = model.rows(memory, snap, folded, changed)
	for _, row in rows do
		if row.kind == "group" then
			row.title = t("part." .. row.title)
		end
	end
	return {
		rows = tern.json.array(rows),
		look = (if states.icons then "" else " bare")
			.. (if states.icon_tiles then "" else " flat")
			.. (if states.icon_colors then "" else " gray")
			.. (if states.tab_folders then "" else " slim"),
		parts = parts,
		options = options,
		asked = asked,
		text = { lang = t("lang"), button = t("button"), hint = t("hint"), back = t("back") },
	}
end

-- Goes with sending the list: Tern draws it before it gets to this timer. On a
-- Mac os.clock stands still in a sleep, which os.time tells.
local function watch()
	local since, at = os.clock(), os.time()
	tern.timer(1, function()
		if back then
			return
		elseif os.clock() - since < DRAW_S and os.time() - at < 2 then
			pause = 1
		else
			back = pause
			pause = math.min(pause * 2, 60)
		end
	end)
end

local function look(cx: WindowCx)
	if not mounted then
		return
	end
	local list = contents(cx)
	local text = tern.json.encode(list)
	if text ~= sent then
		sent = text
		tern.ui.update(MOUNT, list)
		watch()
	end
end

-- --------------------------------------------------------------- the clicks

local function tab_info(cx: WindowCx, id: number): TabInfo?
	for _, tab in cx.session:tabs() do
		if tab.id == id then
			return tab
		end
	end
	return nil
end

local function rename(cx: WindowCx, id: number)
	local tab = tab_info(cx, id)
	if tab == nil then
		return
	end
	cx:prompt({ value = tab.name or tab.title, placeholder = "Tab name", icon = "pen", action = "rename" })
		:next(function(text: string?, _err: any, cx: WindowCx?)
			-- The tab can close while the field is open.
			if text and cx and tab_info(cx, id) then
				cx.layout:name_tab(id, text)
				look(cx)
			end
		end)
end

local function retry(cx: WindowCx, id: number)
	for _, host in cx.hosts:list() do
		if host.id == id and host.address then
			-- Adding a host the window already has connects it again.
			cx.hosts:add(host.address):next(function(_host: any, err: any, cx: WindowCx?)
				if err and cx then
					cx:toast("error", `Could not reconnect to {host.name}`, tostring(err))
				end
			end)
		end
	end
end

-- What the list sends, by event name, with the id of the row it is about.
-- The list can be a moment old, so every id is looked up first.
local actions: { [string]: (cx: WindowCx, id: number) -> () } = {
	tab = function(cx, id)
		local tab = tab_info(cx, id)
		if tab then
			cx.layout:focus(tab.pane)
		end
	end,
	pane = function(cx, id)
		if cx.session:pane(id) then
			cx.layout:focus(id)
		end
	end,
	fold = function(_cx, id)
		local key = tostring(id)
		folded[key] = if folded[key] then nil else true
		tern.kv.set("folded", folded)
	end,
	option = function(_cx, id)
		local option = model.OPTIONS[id]
		if option then
			local on = not model.options(changed)[option.key]
			changed[option.key] = if on == option.on then nil else on
			tern.kv.set("options", changed)
		end
	end,
	new = function(cx, id)
		for _, session in cx.session:sessions() do
			if session.id == id then
				if not session.current then
					cx.sessions:switch(id)
				end
				cx.layout:new_tab()
				return
			end
		end
	end,
	rename = rename,
	["close-pane"] = function(cx, id)
		if cx.session:pane(id) then
			cx.layout:close(id)
		end
	end,
	["close-tab"] = function(cx, id)
		for _, pane in cx.session:panes() do
			if pane.tab == id then
				cx.layout:close(pane.pane)
			end
		end
	end,
	retry = retry,
}

-- ---------------------------------------------------------------- the mount

local start: (cx: WindowCx) -> ()

local function rest()
	mounted = false
	if timer then
		timer:cancel()
		timer = nil
	end
end

-- Puts the list up anew, in two steps: a new one in the same moment as the old
-- goes would only be more of the old, which Tern leaves as it is. `tick` goes on
-- meanwhile and tries again when that fails.
local function again()
	mounted = false
	tern.ui.unmount(MOUNT)
	tern.timer(1, function(cx)
		if cx and timer and not mounted then
			start(cx)
		end
	end)
end

local function tick(cx: WindowCx?)
	timer = tern.timer(BEAT_MS, tick)
	beats += 1
	if cx and beats * BEAT_MS >= LOOK_MS then
		beats = 0
		if back == 1 or not mounted then
			again()
		else
			back = if back then back - 1 else nil
			look(cx)
		end
	end
end

function start(cx: WindowCx)
	back = nil
	local list = contents(cx)
	sent = tern.json.encode(list)
	tern.ui.mount(MOUNT, {
		slot = SLOT,
		model = list,
		event = function(ev, cx)
			local act, id = actions[ev.ev], tonumber(ev.value)
			if act and id then
				act(cx, id)
				look(cx)
			end
		end,
		-- Tern refused the mount or took it down, and shows its own tabs. The
		-- choice stands: the command, or the next window, tries again.
		closed = function(reason, err, cx: WindowCx?)
			rest()
			if cx then
				cx:toast("error", "Pane Tree could not stay in the sidebar", tostring(err or reason))
			end
		end,
	})
	watch()
	mounted = true
	timer = timer or tern.timer(BEAT_MS, tick)
end

tern.command({
	id = "toggle",
	title = "Switch between Pane Tree and Tern's side tabs",
	icon = "tabs-v",
	keys = { if tern.runtime.os == "macos" then "ctrl+cmd+s" else "ctrl+alt+shift+z" },
	run = function(cx)
		if mounted then
			rest()
			tern.ui.unmount(MOUNT)
		else
			-- What ran while the list was away started at a time it can't know.
			memory = model.memory()
			start(cx)
		end
		tern.kv.set("off", if mounted then nil else true)
	end,
})

-- Again whenever the language changes: that replaces its title.
local function options_command()
	tern.command({
		id = "options",
		title = t("command"),
		icon = "sliders",
		available = function()
			return mounted
		end,
		run = function(cx)
			asked += 1
			look(cx)
		end,
	})
end
options_command()

-- `tern.on` typed for the window events used here: its overloads in
-- tern.d.luau don't match a handler with typed parameters.
local on = (tern.on :: any) :: (name: string, fn: (ev: any, cx: WindowCx) -> ()) -> ()

on("locale", function(_ev, cx)
	options_command()
	look(cx)
end)
on("pane_created", function(ev, cx)
	model.created(memory, ev.pane)
	look(cx)
end)
on("agent_finished", function(ev, cx)
	-- `exited` says nothing of how: a crash is no finish.
	local pane = cx.session:pane(ev.pane)
	local failed = ev.result == "failed" or (pane ~= nil and (pane.exited or 0) ~= 0)
	model.finished(memory, ev.pane, if failed then "failed" else "done", tern.now())
	look(cx)
end)
on("command_finished", function(ev, cx)
	model.finished(memory, ev.pane, if ev.status == 0 then "done" else "failed", tern.now())
	look(cx)
end)
for _, name in { "focus", "pane_closed", "tab_created", "tab_closed", "command_started", "agent_state", "session_ended" } do
	on(name, function(_ev, cx)
		look(cx)
	end)
end

on("unload", function()
	if mounted then
		tern.kv.set("memory", model.save(memory, tern.now(), os.time()))
	end
end)

-- A plugin loads before the window can be read; the first timer has a `cx`.
tern.timer(0, function(cx)
	if cx and tern.kv.get("off") ~= true then
		start(cx)
	end
end)
