-- The list itself, drawn from the rows window.luau sends. It keeps no state
-- of its own but the question on screen; clicks go back as an event named
-- after the action, with the row's id.

local kit = tern.kit
local view = kit.view()

local HOST_STATE = {
	connecting = "Connecting",
	reconnecting = "Reconnecting",
	stalled = "No answer",
	verify = "Verify its key",
	failed = "Disconnected",
}
local MOTION = { flip = 220, exit = 120 }

-- What a confirmed close closes: { event, id }.
local closing = nil
-- The shown tab, to bring it into sight when it changes.
local current = nil
-- The tab a link at the top was just clicked for: showing it leaves the list
-- where it is, for the next link.
local staying = nil
-- The host heading just clicked to fold, until its tabs are gone.
local folding = nil
-- That heading once folded, while the pointer is on it: room below the list
-- lets it stay there even when it is the last. Then the rows to draw again.
local holding = nil
local latest = nil
local render
-- The options' menu: the part of the list it is about (nil: all, to pick one),
-- where it was opened (nil: at its button), the option just picked in it, to
-- open it again on, and the last time the command asked.
local menu_part = nil
local menu_at = nil
local picked = nil
local asked = 0

local function send(ui, node, event, id)
	ui.send(node.key, event, tostring(id))
end

-- Its button takes the answers wherever it opens. Tern's menus have none inside
-- them, so a part's options take the place of the parts.
local function open_menu(ui, select)
	local items = {}
	if menu_part == nil then
		for i, part in latest.parts do
			items[i] = { id = part.id, label = part.label, keys = "❯" }
		end
	else
		for _, option in latest.options do
			if option.part == menu_part then
				table.insert(items, {
					id = tostring(option.id),
					label = option.label,
					keys = if option.on then "✓" else nil,
				})
				if option.whole then
					table.insert(items, "-")
				end
			end
		end
		table.insert(items, "-")
		table.insert(items, { id = "back", label = latest.text.back, keys = "❮" })
	end
	ui.menu("foot", items, { x = menu_at and menu_at.x, y = menu_at and menu_at.y, select = select })
end

-- A secondary click on a heading opens the options of its part there.
local function menu_here(part)
	return function(ui, ev)
		menu_part = part
		menu_at = { x = ev.clientX, y = ev.clientY }
		open_menu(ui)
	end
end

local function draw_foot(top)
	local foot = kit.el(top, "foot", "button", {
		class = "pt-foot",
		title = latest.text.hint,
		on = {
			click = function(ui)
				menu_part, menu_at = nil, nil
				open_menu(ui)
			end,
			menu = function(ui, ev, node)
				if ev.value == "" then
					return
				elseif menu_part == nil or ev.value == "back" then
					local from = menu_part
					menu_part = if from then nil else ev.value
					-- Not at once: the menu that closes still hands the focus back.
					ui.after(0, function(ui)
						open_menu(ui, from)
					end)
					return
				end
				for _, option in latest.options do
					if tostring(option.id) == ev.value then
						picked = option
						send(ui, node, "option", option.id)
					end
				end
			end,
		},
	})
	kit.el(foot, "icon", "span", { class = "pt-foot-icon", icon = "sliders" })
	kit.el(foot, "label", "span", { text = latest.text.button })
end

-- A click that sends `event` about `id`.
local function sends(event, id)
	return {
		click = function(ui, _ev, node)
			send(ui, node, event, id)
		end,
	}
end

local function close(ui, node, event, id, what, busy)
	if not busy then
		send(ui, node, event, id)
		return
	end
	closing = { event = event, id = id }
	ui.confirm(node.key, {
		title = `Close this {what}?`,
		message = "Something is still running in it.",
		confirm = "Close",
		destructive = true,
		default = "cancel",
	})
end

-- The events of a tab's row, a pane's or a link's to one.
local function row_events(row)
	return {
		click = function(ui, _ev, node)
			if row.kind == "link" then
				staying = "t" .. row.tab
			end
			send(ui, node, if row.kind == "tab" then "tab" else "pane", row.id)
		end,
		contextmenu = function(ui, ev, node)
			local items = { { id = "rename", label = "Rename Tab…" }, "-" }
			if row.kind ~= "tab" then
				table.insert(items, { id = "close-pane", label = "Close Pane", destructive = true })
			end
			table.insert(items, { id = "close-tab", label = "Close Tab", destructive = true })
			ui.menu(node.key, items, { x = ev.clientX, y = ev.clientY })
		end,
		menu = function(ui, ev, node)
			if ev.value == "rename" then
				send(ui, node, "rename", row.tab)
			elseif ev.value == "close-pane" then
				close(ui, node, "close-pane", row.id, "pane", row.busy)
			elseif ev.value == "close-tab" then
				close(ui, node, "close-tab", row.tab, "tab", row.tab_busy)
			end
		end,
		confirm = function(ui, ev, node)
			local target = closing
			closing = nil
			if target and ev.value == "confirm" then
				send(ui, node, target.event, target.id)
			end
		end,
	}
end

local function tile(parent, key, name, glyph, class, hue)
	local box = kit.el(parent, key, "span", { class = class, ["data-hue"] = hue })
	if name then
		kit.el(box, "i", "span", { class = "pt-icon", icon = name })
	end
	if glyph then
		kit.el(box, "glyph", "span", { class = "pt-glyph", text = glyph })
	end
end

-- What stands at a row's end: a badge, else how long it has been working,
-- else that an open omp is idle.
local function status(parent, row)
	if row.badge then
		kit.el(parent, "badge", "span", { class = "pt-badge", ["data-tone"] = row.badge, text = row.badge })
	elseif row.time then
		kit.el(parent, "time", "span", { class = "pt-time", text = row.time })
	elseif row.doing then
		kit.el(parent, "doing", "span", { class = "pt-idle", text = row.doing })
	end
end

local draw = {}

-- A heading's line: its name, which folds the session it stands for, then how
-- many tabs that has and a `+`, or what is wrong with the connection.
local function heading(head, row)
	local up = row.state == "connected"
	local name
	if row.session then
		local does = if row.folded then "Unfold" else "Fold"
		name = kit.el(head, "fold", "button", {
			class = "pt-fold",
			["aria-expanded"] = if row.folded then "false" else "true",
			title = if row.full then `{row.full}\n{does}` else does,
			on = {
				click = function(ui, _ev, node)
					folding = if row.kind == "host" and not row.folded then row.key else nil
					send(ui, node, "fold", row.session)
				end,
			},
		})
	else
		name = kit.el(head, "label", "div", { class = "pt-fold", title = row.full })
	end
	if row.kind == "host" then
		kit.el(name, "dot", "span", { class = "pt-dot" })
	end
	kit.el(name, "name", "span", { class = "pt-name", text = row.title })
	if row.sub then
		kit.el(name, "own", "span", { class = "pt-own", text = row.sub })
	end
	if row.kind == "host" and not up then
		kit.el(name, "state", "span", { class = "pt-state", text = HOST_STATE[row.state] or row.state })
	elseif row.session then
		kit.el(name, "count", "span", { class = "pt-count", text = tostring(row.count) })
		kit.el(name, "chev", "span", { class = "pt-chev", icon = "chev" })
	end
	if row.retry then
		kit.el(head, "retry", "button", {
			class = "pt-retry",
			text = "Retry",
			title = `Reconnect to {row.full}`,
			on = sends("retry", row.id),
		})
	elseif row.session and up then
		kit.el(head, "add", "button", {
			class = "pt-add",
			icon = "plus",
			title = `New tab in {row.title}`,
			["aria-label"] = `New tab in {row.title}`,
			on = sends("new", row.session),
		})
	end
end

function draw.host(root, row)
	local head = kit.el(root, row.key, "div", {
		class = "pt-host",
		["data-host"] = row.title,
		["data-state"] = row.state,
		motion = MOTION,
		on = {
			contextmenu = menu_here("tab"),
			pointerleave = function(ui)
				if holding == row.key then
					holding = nil
					render(ui, latest)
				end
			end,
		},
	})
	kit.el(head, "rest", "span", { class = "pt-rest" })
	heading(head, row)
	return head
end

function draw.session(root, row)
	heading(kit.el(root, row.key, "div", {
		class = "pt-session" .. (if row.on then " on" else "") .. (if row.nested then " nested" else ""),
		["data-session"] = row.title,
		motion = MOTION,
		on = { contextmenu = menu_here("tab") },
	}), row)
end

function draw.group(root, row)
	heading(kit.el(root, row.key, "div", {
		class = "pt-group",
		["data-group"] = row.key,
		motion = MOTION,
		on = { contextmenu = menu_here(row.key) },
	}), row)
end

local function classes(base, row)
	return base .. (if row.on then " on" else "") .. (if row.last then " last" else "")
end

local function label(row)
	local said = row.badge or row.time or row.doing
	if row.doing == "working" then
		said = `working {row.time}`
	end
	local out = row.title
	local link = row.kind == "link"
	for _, part in { link and row.under or "", link and row.host or "", said or "" } do
		if part ~= "" then
			out ..= `, {part}`
		end
	end
	return out
end

-- A tab's row, and a link's: an icon, a name over what goes under it, a status.
function draw.tab(root, row)
	local tab = kit.el(root, row.key, "button", {
		class = classes(if row.thin then "pt-link thin" elseif row.kind == "link" then "pt-link" else "pt-tab", row),
		["aria-current"] = if row.on then "true" else "false",
		["aria-label"] = label(row),
		["data-doing"] = row.doing,
		title = if row.sub then `{row.title}\n{row.sub}` else row.title,
		motion = MOTION,
		on = row_events(row),
	})
	if row.icon or row.glyph then
		local deck = kit.el(tab, "deck", "span", { class = if row.back then "pt-deck two" else "pt-deck" })
		if row.back then
			tile(deck, "back", row.back, row.back_glyph, "pt-tile back")
		end
		tile(deck, "front", row.icon, row.glyph, "pt-tile", row.hue)
	end
	local text = kit.el(tab, "text", "span", { class = "pt-text" })
	kit.el(text, "title", "span", { class = "pt-title", text = row.title })
	if row.under and row.host and not row.apart then
		local pair = kit.el(text, "pair", "span", { class = "pt-sub pt-pair" })
		kit.el(pair, "under", "span", { class = "pt-in", text = row.under })
		kit.el(pair, "host", "span", { class = "pt-at", text = `, {row.host}` })
	else
		if row.under then
			kit.el(text, "under", "span", { class = "pt-sub pt-in", text = row.under })
		end
		if row.host then
			kit.el(text, "host", "span", { class = "pt-sub pt-at", text = row.host })
		end
	end
	status(tab, row)
	return tab
end
draw.link = draw.tab

function draw.pane(root, row)
	local pane = kit.el(root, row.key, "button", {
		class = classes("pt-pane", row),
		["aria-label"] = label(row),
		title = row.title,
		motion = MOTION,
		on = row_events(row),
	})
	if row.icon or row.glyph then
		tile(pane, "icon", row.icon, row.glyph, "pt-tile", row.hue)
	end
	kit.el(pane, "title", "span", { class = "pt-title", text = row.title })
	status(pane, row)
end

function render(ui, data)
	latest = data
	local shown, shown_node = nil, nil
	local folded = nil
	local held = false
	for _, row in data.rows do
		if row.folded and row.key == folding then
			holding = row.key
		end
		held = held or (row.folded == true and row.key == holding)
	end
	if not held then
		holding = nil
	end
	view.render(ui, "", nil, function(top)
		local root = kit.el(top, "root", "div", {
			class = "pt-root" .. data.look .. (if held then " held" else ""),
			lang = data.text.lang,
			role = "navigation",
			["aria-label"] = "Tabs",
		})
		-- One part for the links and one for each host: a host's heading stays
		-- at the top for as long as its part does.
		local part, key = nil, nil
		for _, row in data.rows do
			local want = key
			if row.kind == "group" then
				want = "links"
			elseif row.kind == "host" then
				want = row.key
			elseif row.kind == "session" and not row.nested then
				want = "sessions"
			end
			if want ~= key then
				part, key = kit.el(root, want, "div", { class = "pt-part" }), want
			end
			local node = draw[row.kind](part, row)
			if row.kind == "tab" and row.on then
				shown, shown_node = row.key, node.key
			end
			if row.folded and row.key == folding then
				folded = node.key
			end
		end
		draw_foot(top)
	end)
	if folded then
		-- Its tabs scrolled away with it at the top: without this the next
		-- host would slide over it, under the pointer.
		folding = nil
		ui.scroll_into_view(folded .. "/rest", "nearest")
	end
	if shown ~= current then
		current = shown
		if shown and shown ~= staying then
			ui.scroll_into_view(shown_node, "nearest")
		end
		staying = nil
	end
	-- The menu closes on a choice: open again once that shows, for the next.
	for _, option in data.options do
		if picked and option.id == picked.id and option.on ~= picked.on then
			picked = nil
			open_menu(ui, tostring(option.id))
		end
	end
	if data.asked ~= asked then
		asked = data.asked
		menu_part, menu_at = nil, nil
		open_menu(ui)
	end
end

return {
	mount = function(ui, data)
		asked = data.asked
		render(ui, data)
	end,
	update = render,
	event = function(ui, ev)
		view.event(ui, ev)
	end,
}
