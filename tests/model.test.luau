--!strict
-- Run with `luau tests/model.test.luau`: the row model without Tern.

local model = require("../plugin/model")

local failures = 0
local function eq(name: string, got: any, want: any)
	if got ~= want then
		failures += 1
		print(`FAIL {name}: got {tostring(got)}, want {tostring(want)}`)
	end
end

-- ---------------------------------------------------------------- fixtures

local function pane(id: number, tab: number?, extra: { [string]: any }?): any
	local p: { [string]: any } = {
		pane = id, tab = tab, title = "pane " .. id, cwd = "/work/" .. id, program = "zsh", kind = "terminal",
		busy = false, alert = false, focused = false, floating = false, parked = false,
	}
	for k, v in extra or {} :: { [string]: any } do
		p[k] = v
	end
	return p
end

local function tab(id: number, focus: number, extra: { [string]: any }?): any
	local t: { [string]: any } =
		{ id = id, session = 1, position = 1, pane = focus, title = "tab " .. id, cwd = "/work", program = "zsh", panes = 1, busy = false }
	for k, v in extra or {} :: { [string]: any } do
		t[k] = v
	end
	return t
end

local LOCAL = { id = 0, name = "mac", kind = "local", state = "connected", current = true, sessions = { 1 }, panes = {} }

-- A window with one session holding `tabs`, over `panes`.
local function snap(now: number, tabs: { any }, panes: { any }, extra: { [string]: any }?): any
	local ids, layouts = {}, {}
	for i, t in tabs do
		ids[i] = t.id
		local leaves, floats = {}, {}
		for _, p in panes do
			if p.tab == t.id then
				if p.floating then
					table.insert(floats, { pane = p.pane, over = t.pane, corner = "br" })
				else
					table.insert(leaves, p.pane)
				end
			end
		end
		local root: any = { pane = leaves[1] }
		for n = 2, #leaves do
			root = { id = n, split = "right", ratio = 0.5, root, { pane = leaves[n] } }
		end
		layouts[t.id] = { tab = t.id, root = root, floats = floats, zoomed = false, focus = t.pane }
	end
	local s: { [string]: any } = {
		now = now,
		home = "/Users/me",
		sessions = { { id = 1, name = "Default", current = true, locked = false, tabs = ids } },
		tabs = tabs,
		panes = panes,
		agents = {},
		layouts = layouts,
		hosts = { LOCAL },
	}
	for k, v in extra or {} :: { [string]: any } do
		s[k] = v
	end
	return s
end

local function agent(id: number, state: string): any
	return { pane = id, state = state, cwd = "/work" }
end

local function rows(mem: any, s: any, folded: { [string]: boolean }?, options: { [string]: boolean }?): ({ any }, { [string]: any })
	model.observe(mem, s)
	local list = model.rows(mem, s, folded or {}, options or {})
	local by = {}
	for _, r in list do
		by[r.key] = r
	end
	return list, by
end

local function keys(list: { any }): string
	local out = {}
	for i, r in list do
		out[i] = r.key
	end
	return table.concat(out, " ")
end

-- ------------------------------------------------------------------- clock

eq("clock 0", model.clock(0), "0s")
eq("clock 59.999s", model.clock(59999), "59s")
eq("clock 1m", model.clock(60000), "1m")
eq("clock under an hour", model.clock(3599999), "59m")
eq("clock 1h", model.clock(3600000), "1h")
eq("clock 1h 3m", model.clock(3780000), "1h 3m")
eq("clock at least", model.clock(120000, true), "2m+")
eq("clock never negative", model.clock(-5), "0s")

-- -------------------------------------------------------------- agent turns

do -- already working when first seen: the start is unknown
	local mem = model.memory()
	local p = pane(1, 10, { kind = "agent", busy = true, running = { line = "omp", ms = 10800000 } })
	local _, by = rows(mem, snap(5000, { tab(10, 1) }, { p }, { agents = { agent(1, "working") } }))
	eq("first seen working", by.t10.time, "0s+")
	_, by = rows(mem, snap(125000, { tab(10, 1) }, { p }, { agents = { agent(1, "working") } }))
	eq("first seen working, later", by.t10.time, "2m+")
end

do -- seen idle first: the turn counts from its start, not from omp's launch
	local mem = model.memory()
	local idle = pane(1, 10, { kind = "agent", running = { line = "omp", ms = 10800000 } })
	local busy = pane(1, 10, { kind = "agent", busy = true, running = { line = "omp", ms = 10801000 } })
	local _, by = rows(mem, snap(1000, { tab(10, 1) }, { idle }, { agents = { agent(1, "idle") } }))
	eq("idle shows no time", by.t10.time, nil)
	_, by = rows(mem, snap(2000, { tab(10, 1) }, { busy }, { agents = { agent(1, "working") } }))
	eq("turn starts at 0s", by.t10.time, "0s")
	-- A question pauses the turn without ending it, busy or not.
	_, by = rows(mem, snap(20000, { tab(10, 1) }, { idle }, { agents = { agent(1, "waiting_input") } }))
	eq("waiting badge", by.t10.badge, "waiting")
	eq("waiting hides the time", by.t10.time, nil)
	_, by = rows(mem, snap(32000, { tab(10, 1) }, { busy }, { agents = { agent(1, "working") } }))
	eq("turn goes on after the answer", by.t10.time, "30s")
	_, by = rows(mem, snap(33000, { tab(10, 1) }, { idle }, { agents = { agent(1, "idle") } }))
	eq("turn over", by.t10.time, nil)
	_, by = rows(mem, snap(40000, { tab(10, 1) }, { busy }, { agents = { agent(1, "working") } }))
	eq("next turn starts over", by.t10.time, "0s")
end

do -- a pane this window created counts as seen
	local mem = model.memory()
	model.observe(mem, snap(0, {}, {}))
	model.created(mem, 1)
	local p = pane(1, 10, { kind = "agent", busy = true })
	local _, by = rows(mem, snap(1000, { tab(10, 1) }, { p }, { agents = { agent(1, "working") } }))
	eq("created pane has an exact start", by.t10.time, "0s")
end

do -- an agent typed at a shell is no `cx.agents` entry but still reports turns
	local mem = model.memory()
	local idle = pane(1, 10, { program = "claude", running = { line = "claude", ms = 600000 } })
	local busy = pane(1, 10, { program = "claude", busy = true, running = { line = "claude", ms = 601000 } })
	rows(mem, snap(1000, { tab(10, 1) }, { idle }))
	local _, by = rows(mem, snap(2000, { tab(10, 1) }, { busy }))
	eq("typed agent counts its turn", by.t10.time, "0s")
end

do -- plain commands carry their own time
	local mem = model.memory()
	local p = pane(1, 10, { program = "xmake", busy = true, running = { line = "xmake build", ms = 247000 } })
	local _, by = rows(mem, snap(1000, { tab(10, 1) }, { p }))
	eq("command time", by.t10.time, "4m")
	eq("command replaces the path", by.t10.sub, "xmake build")
end

-- ----------------------------------------------------------------- outcomes

do -- done, seen, then a bell: the old outcome must not come back
	local mem = model.memory()
	local quiet = pane(1, 10)
	local loud = pane(1, 10, { alert = true })
	local other = pane(2, 11, { focused = true })
	local tabs = { tab(10, 1), tab(11, 2) }
	rows(mem, snap(1000, tabs, { quiet, other }))
	model.finished(mem, 1, "done", 1500)
	local _, by = rows(mem, snap(1500, tabs, { loud, other }))
	eq("done", by.t10.badge, "done")
	_, by = rows(mem, snap(3000, tabs, { quiet, other }))
	eq("seen", by.t10.badge, nil)
	_, by = rows(mem, snap(4000, tabs, { loud, other }))
	eq("bell after a seen finish", by.t10.badge, "alert")
end

do -- a finish that raised no alert (you were watching) expires
	local mem = model.memory()
	local other = pane(2, 11, { focused = true })
	local tabs = { tab(10, 1), tab(11, 2) }
	rows(mem, snap(1000, tabs, { pane(1, 10), other }))
	model.finished(mem, 1, "done", 1000)
	rows(mem, snap(2000, tabs, { pane(1, 10), other }))
	rows(mem, snap(3500, tabs, { pane(1, 10), other }))
	local _, by = rows(mem, snap(4000, tabs, { pane(1, 10, { alert = true }), other }))
	eq("bell after a watched finish", by.t10.badge, "alert")
end

do -- an alert that comes a moment after the event keeps the outcome
	local mem = model.memory()
	local other = pane(2, 11, { focused = true })
	local tabs = { tab(10, 1), tab(11, 2) }
	model.finished(mem, 1, "failed", 1000)
	rows(mem, snap(1000, tabs, { pane(1, 10), other }))
	local _, by = rows(mem, snap(1250, tabs, { pane(1, 10, { alert = true }), other }))
	eq("late alert", by.t10.badge, "failed")
end

do -- new work drops the last outcome
	local mem = model.memory()
	local other = pane(2, 11, { focused = true })
	local tabs = { tab(10, 1), tab(11, 2) }
	rows(mem, snap(0, tabs, { pane(1, 10), other }))
	model.finished(mem, 1, "done", 1000)
	rows(mem, snap(1000, tabs, { pane(1, 10, { alert = true }), other }))
	rows(mem, snap(2000, tabs, { pane(1, 10, { alert = true, busy = true, running = { line = "make", ms = 100 } }), other }))
	local _, by = rows(mem, snap(3000, tabs, { pane(1, 10, { alert = true }), other }))
	eq("outcome of older work", by.t10.badge, "alert")
end

-- ------------------------------------------------------------------ reloads

do -- the plugin's next run goes on from what the last knew, by a clock of its own
	local tabs = { tab(10, 1), tab(11, 2), tab(12, 3), tab(13, 4) }
	local function at(now: number, first: string): any
		return snap(now, tabs, {
			pane(1, 10, { busy = first == "working" }),
			pane(2, 11, { busy = true }),
			pane(3, 12, { alert = true }),
			pane(4, 13, { focused = true }),
		}, { agents = { agent(1, first), agent(2, "working"), agent(3, "idle") } })
	end
	local mem = model.memory()
	rows(mem, at(1000, "idle"))
	model.finished(mem, 3, "failed", 1500)
	rows(mem, at(2000, "working"))
	local saved = model.save(mem, 62000, 900)
	local _, by = rows(model.restore(saved, 50, 901), at(1050, "working"))
	eq("a time goes on", by.t10.time, "1m")
	eq("a least time stays one", by.t11.time, "1m+")
	eq("an outcome stays", by.t12.badge, "failed")
	-- In a longer break a turn can end and the next begin.
	_, by = rows(model.restore(saved, 50, 960), at(1050, "working"))
	eq("no time after a break", by.t10.time, "0s+")
	eq("no outcome after a break", by.t12.badge, "alert")
end

-- ------------------------------------------------------- what needs you, works

do -- panes that need you, the most pressing first; their tabs stay in place
	local mem = model.memory()
	local tabs = { tab(10, 1), tab(11, 2, { name = "build" }), tab(12, 4) }
	local panes = {
		pane(1, 10, { focused = true, alert = true }),
		pane(2, 11, { alert = true, title = "make" }),
		pane(3, 11, { alert = true, title = "test" }),
		pane(4, 12, { kind = "agent", title = "omp" }),
		pane(5, 12),
	}
	local agents = { agents = { agent(4, "waiting_input") } }
	model.observe(mem, snap(0, tabs, panes, agents))
	model.finished(mem, 2, "done", 0)
	model.finished(mem, 3, "failed", 0)
	local list, by = rows(mem, snap(100, tabs, panes, agents))
	eq("need order", keys(list), "need n4 n3 n2 s1 t10 t11 p2 p3 t12 p4 p5")
	eq("need heading", `{by.need.title} {by.need.count}`, "need 3")
	eq("need badges", `{by.n3.badge} {by.n4.badge} {by.n2.badge}`, "failed waiting done")
	eq("a link opens its pane", `{by.n3.id} {by.n3.tab}`, "3 11")
	eq("a link goes by its tab, over what runs there", `{by.n3.title} | {by.n3.under}`, "build | test")
	eq("the pane in its tab has the badge too", by.p3.badge, "failed")
	eq("the shown tab needs no link", by.n1, nil)
end

do -- agents at work, in the order they started; other commands are left out
	local mem = model.memory()
	local tabs = { tab(10, 1), tab(11, 2), tab(12, 3) }
	local function at(now: number, first: string, second: string): any
		return snap(now, tabs, {
			pane(1, 10, { kind = "agent", busy = first == "working", title = "one" }),
			pane(2, 11, { kind = "agent", busy = second == "working", focused = true, title = "two" }),
			pane(3, 12, { program = "vite", busy = true, running = { line = "vite", ms = 90000000 } }),
		}, { agents = { agent(1, first), agent(2, second) } })
	end
	rows(mem, at(0, "idle", "idle"))
	rows(mem, at(1000, "idle", "working"))
	local list, by = rows(mem, at(61000, "working", "working"))
	eq("work order", keys(list), "work w2 w1 s1 t10 t11 t12")
	eq("work times", `{by.w2.time} {by.w1.time}`, "1m 0s")
	eq("a server shows its time in place", by.t12.time, "25h")
	list, by = rows(mem, at(62000, "waiting_input", "idle"))
	eq("a question moves it", keys(list), "need n1 s1 t10 t11 t12")
end

do -- every omp that is open is under one heading, whatever it is doing
	local mem = model.memory()
	local tabs = { tab(10, 1, { name = "ocr" }), tab(11, 2), tab(12, 4), tab(13, 6) }
	local function at(now: number, busy: boolean): any
		return snap(now, tabs, {
			pane(1, 10, { kind = "agent", title = "🧪 OCR: Hangul", focused = true }),
			pane(2, 11, { kind = "agent", title = "omp", cwd = "/work/api" }),
			pane(3, 11),
			pane(4, 12, { kind = "agent", busy = busy, title = "🔑 AUTH: Keys" }),
			pane(6, 13, { kind = "agent", program = "claude" }),
			pane(7, nil, { kind = "agent", parked = true }),
		}, { agents = {
			{ pane = 1, state = "idle", omp_session_file = "/a" },
			{ pane = 2, state = "idle", omp_session_file = "/b" },
			{ pane = 4, state = if busy then "working" else "idle", omp_session_file = "/c" },
			{ pane = 6, state = "idle" },
			{ pane = 7, state = "idle", omp_session_file = "/d" },
		} })
	end
	rows(mem, at(0, false))
	local list, by = rows(mem, at(1000, true))
	eq("one at work is there too", keys(list), "work w4 omp o1 o2 o4 s1 t10 t11 p2 p3 t12 t13")
	eq("by its tab's name, else its folder", `{by.o1.title} | {by.o2.title}`, "ocr | work")
	list, by = rows(mem, at(1000, true), nil, { works = false })
	eq("without the work group", keys(list), "omp o1 o2 o4 s1 t10 t11 p2 p3 t12 t13")
	eq("with its time", by.o4.time, "0s")
	eq("turned off", keys((rows(mem, at(1000, true), nil, { omps = false }))), "work w4 s1 t10 t11 p2 p3 t12 t13")
end

do -- an open omp says its host and what it is doing, each unless turned off
	local tabs = { tab(10, 1, { name = "a" }), tab(11, 2, { name = "b" }), tab(12, 3, { name = "c" }), tab(20, 4, { name = "d" }) }
	local mem = model.memory()
	local function at(now: number, second: string, extra: { [string]: any }?): any
		local s = snap(now, tabs, {
			pane(1, 10, { kind = "agent", program = "omp", focused = true }),
			pane(2, 11, { kind = "agent", program = "omp", busy = second == "working", alert = extra and extra.alert }),
			pane(3, 12, { kind = "agent", program = "omp" }),
			pane(4, 20, { kind = "agent", program = "omp" }),
		}, { agents = { agent(1, "waiting_input"), agent(2, second), agent(3, "idle"), agent(4, "idle") } })
		s.sessions = {
			{ id = 1, name = "Default", current = true, locked = false, tabs = { 10, 11, 12 } },
			{ id = 7, name = "Default", current = false, locked = false, tabs = { 20 } },
		}
		s.hosts = {
			LOCAL,
			{ id = 1, name = "Ann@PC", kind = "remote", state = "connected", sessions = { 7 }, panes = {} },
		}
		return s
	end
	local function said(by: { [string]: any }, key: string): string
		local r = by[key]
		return `{r.host} {r.doing} {r.badge} {r.time}`
	end
	local all = { needs = false, works = false }
	rows(mem, at(0, "idle"), nil, all)
	local list, by = rows(mem, at(1000, "working"), nil, all)
	eq("open omps", keys(list), "omp o1 o2 o3 o4 h0 t10 t11 t12 h1 t20")
	eq("waiting", said(by, "o1"), "mac waiting waiting nil")
	eq("working", said(by, "o2"), "mac working nil 0s")
	eq("idle", said(by, "o3"), "mac idle nil nil")
	eq("on the other host", said(by, "o4"), "PC idle nil nil")

	_, by = rows(mem, at(2000, "working", { alert = true }), nil, all)
	eq("a bell doesn't hide the work", said(by, "o2"), "mac working nil 1s")
	model.finished(mem, 2, "done", 3000)
	_, by = rows(mem, at(3000, "idle", { alert = true }), nil, all)
	eq("idle, its end unseen", said(by, "o2"), "mac idle done nil")

	_, by = rows(mem, at(4000, "working"), nil, { needs = false, works = false, omp_hosts = false })
	eq("no hosts", said(by, "o1") .. ", " .. said(by, "o2"), "nil waiting waiting nil, nil working nil 0s")
	_, by = rows(mem, at(4000, "working"), nil, { needs = false, works = false, omp_states = false })
	eq("no states", said(by, "o1") .. ", " .. said(by, "o2"), "mac nil nil nil, mac nil nil nil")
	eq("its tab still says it", by.t10.badge, "waiting")

	eq("a host with nothing to stand apart from", `{by.o1.host} {by.o1.apart}`, "mac nil")
	local named = at(4000, "working")
	named.panes[1].title = "🧪 OCR: Hangul"
	_, by = rows(mem, named, nil, all)
	eq("the host on its own line", `{by.o1.title} {by.o1.under} {by.o1.host} {by.o1.apart}`, "a 🧪 OCR: Hangul mac true")
	_, by = rows(mem, named, nil, { needs = false, works = false, omp_host_lines = false })
	eq("or after the session", `{by.o1.host} {by.o1.apart}`, "mac nil")

	local one = at(6000, "idle")
	one.hosts = { { id = 0, name = "mac", kind = "local", state = "connected", sessions = { 1, 7 } } }
	_, by = rows(mem, one)
	eq("one host goes unnamed", said(by, "o3"), "nil idle nil nil")
end

do -- a link goes by its tab's name, over its session's
	local site = "/Users/me/projects/site"
	local tabs = {
		tab(10, 1, { name = "shop" }),
		tab(11, 2, { title = "🧪 OCR: Hangul", cwd = site }),
		tab(12, 3, { title = "~/projects/site", cwd = site }),
	}
	local s = snap(0, tabs, {
		pane(1, 10, { program = "omp", title = "🧪 PAY: Refunds" }),
		pane(4, 10, { program = "omp", title = "omp" }),
		pane(2, 11, { program = "omp", title = "🧪 OCR: Hangul" }),
		pane(3, 12, { program = "omp", title = "omp" }),
	}, { agents = { agent(1, "idle"), agent(2, "idle"), agent(3, "idle"), agent(4, "idle") } })
	local function names(id: number, options: { [string]: boolean }?): string
		local _, by = rows(model.memory(), s, nil, options)
		return `{by["o" .. id].title} | {by["o" .. id].under}`
	end
	eq("a named tab", names(1), "shop | 🧪 PAY: Refunds")
	eq("its session has no name", names(4), "shop | nil")
	eq("a tab without a name", names(2), "🧪 OCR: Hangul | ~/projects/site")
	eq("nor has its session one", names(3), "site | ~/projects/site")
	eq("the session first", names(1, { omp_tabs = false }), "🧪 PAY: Refunds | shop")
	eq("the session first, without a name", names(4, { omp_tabs = false }), "shop | nil")
	eq("only the tab's", names(1, { omp_names = false }), "shop | nil")
	eq("only the session's", names(1, { omp_tabs = false, omp_names = false }), "🧪 PAY: Refunds | nil")
	local _, by = rows(model.memory(), s, nil, { omp_names = false })
	eq("the tooltip says both", by.o1.sub, "🧪 PAY: Refunds")
	_, by = rows(model.memory(), s, nil, { name_icons = false })
	eq("no icons in names", `{by.o1.under} | {by.o2.title} | {by.t11.title} | {by.p1.title}`, "PAY: Refunds | OCR: Hangul | OCR: Hangul | PAY: Refunds")
	eq("the row's icon stays", by.o1.glyph, "🧪")
	eq("nothing else is cut", `{by.o3.title} | {by.t10.title}`, "site | shop")
end

do -- each option changes its own part of the list, and no other
	local tabs = { tab(10, 1, { name = "a" }), tab(11, 2, { name = "b" }), tab(12, 3, { name = "c" }) }
	local s = snap(0, tabs, {
		pane(1, 10, { focused = true }),
		pane(2, 11, { program = "omp", title = "🧪 ASK: one" }),
		pane(3, 12, { program = "omp", title = "🧪 RUN: two", busy = true }),
		pane(4, 12, { program = "vite", title = "vite", busy = true, running = { line = "vite", ms = 60000 } }),
	}, { agents = { agent(2, "waiting_input"), agent(3, "working") } })
	s.sessions = {
		{ id = 1, name = "Default", current = true, locked = false, tabs = { 10, 11 } },
		{ id = 7, name = "Default", current = false, locked = false, tabs = { 12 } },
	}
	s.hosts = {
		LOCAL,
		{ id = 1, name = "PC", kind = "remote", state = "connected", sessions = { 7 }, panes = {} },
	}
	local mem = model.memory()
	model.observe(mem, s)
	local PART: { [string]: string } = { n = "need", w = "work", o = "omp" }
	local function parts(changed: { [string]: boolean }): { [string]: string }
		local out = { need = "", work = "", omp = "", tab = "" }
		for _, r in model.rows(mem, s, {}, changed) do
			local fields = {}
			for k, v in r :: any do
				table.insert(fields, `{k}={v}`)
			end
			table.sort(fields)
			local part = if r.kind == "group" then r.key elseif r.kind == "link" then PART[string.sub(r.key, 1, 1)] else "tab"
			out[part] ..= table.concat(fields, " ") .. "\n"
		end
		return out
	end
	local before = parts({})
	for _, option in model.OPTIONS do
		if option.part ~= "icon" then
			local after = parts({ [option.key] = not option.on })
			for part, was in before do
				eq(`{option.key} changes {part}`, after[part] ~= was, part == option.part)
			end
		end
	end
end

do -- the open omp you are in is the one marked, and the mark moves with you
	local mem = model.memory()
	local tabs = { tab(10, 1), tab(11, 2), tab(12, 4) }
	local function marked(focused: number, folded: { [string]: boolean }?): string
		local panes = {
			pane(1, 10, { program = "omp" }),
			pane(2, 11, { program = "omp" }),
			pane(3, 11, { program = "omp", busy = true }),
			pane(4, 12),
		}
		panes[focused].focused = true
		local agents = { agents = { agent(1, "idle"), agent(2, "idle"), agent(3, "working") } }
		local out = {}
		for _, r in (rows(mem, snap(0, tabs, panes, agents), folded)) do
			if r.on and r.kind ~= "session" then
				table.insert(out, r.key)
			end
		end
		return table.concat(out, " ")
	end
	eq("a tab's only omp", marked(1), "o1 t10")
	eq("one of two in a split", marked(2), "o2 t11 p2")
	eq("the other one, at work", marked(3), "o3 t11 p3")
	eq("no omp", marked(4), "t12")
	eq("its session folded", marked(1, { ["1"] = true }), "o1")
end

do -- an omp that quit is not open, whether Tern still lists it or not
	local function top(program: string, agents: { any }): string
		return keys((rows(model.memory(), snap(0, { tab(10, 1) }, { pane(1, 10, { program = program }) }, { agents = agents }))))
	end
	eq("open", top("omp", { agent(1, "idle") }), "omp o1 s1 t10")
	eq("exited", top("omp", { { pane = 1, state = "exited", omp_session_file = "/a" } }), "s1 t10")
	eq("back at the shell", top("zsh", {}), "s1 t10")
	-- Tern cuts folders off at a `/`: from a Windows host they come along.
	eq("by its path on Windows", top([[C:\Users\Ann\AppData\Local\Tern\omp\bin\omp.exe]], { agent(1, "idle") }), "omp o1 s1 t10")
	eq("another agent in a folder of that name", top([[C:\omp\claude.exe]], { agent(1, "idle") }), "s1 t10")
	-- And at a space: the line it runs has all of the path, as PowerShell, Git
	-- Bash and a hand write it.
	local function by_line(program: string, line: string): string
		return top(program, { { pane = 1, state = "idle", running = { line = line } } })
	end
	eq("by a path with a space", by_line([[C:\Users\Ann]], [[C:\Users\Ann Lee\Tern\omp\bin\omp.exe --restore C:\Users\Ann Lee\s.jsonl]]), "omp o1 s1 t10")
	eq("with the space escaped", by_line([[C:\\Users\\Ann\]], [[C:\\Users\\Ann\ Lee\\Tern\\omp\\bin\\omp.exe --restore C:\\s.jsonl]]), "omp o1 s1 t10")
	eq("in quotes", by_line("&", [[& 'C:\Users\Ann Lee\Tern\omp\bin\OMP.EXE' --resume]]), "omp o1 s1 t10")
	eq("another agent told of omp", by_line([[C:\Users\Ann]], [[C:\Users\Ann Lee\claude.exe --add-dir C:\Tern\omp\bin\omp.exe]]), "s1 t10")
	eq("another program of a like name", by_line([[C:\Users\Ann]], [[C:\Users\Ann Lee\chomp.exe]]), "s1 t10")
	-- Opened by Tern instead of typed at a prompt, that line is its command.
	local function by_command(line: string): string
		return top("&", { { pane = 1, state = "idle", command = line } })
	end
	eq("opened as an agent", by_command([[& 'C:\Users\Ann Lee\Tern\omp\bin\omp.exe' --restore C:\Users\Ann Lee\s.jsonl]]), "omp o1 s1 t10")
	eq("another agent opened, told of omp", by_command([[& 'C:\Users\Ann Lee\claude.exe' --add-dir C:\Tern\omp\bin\omp.exe]]), "s1 t10")
end

do -- what else can be chosen
	local mem = model.memory()
	local tabs = { tab(10, 1), tab(11, 2) }
	local function at(now: number, state: string): any
		return snap(now, tabs, {
			pane(1, 10, { focused = true }),
			pane(2, 11),
			pane(3, 11, { kind = "agent", busy = state == "working" }),
			pane(4, 11, { program = "vite", busy = true, running = { line = "vite", ms = 60000 + now } }),
		}, { agents = { agent(3, state) } })
	end
	rows(mem, at(0, "idle"))
	eq("commands count as work", keys((rows(mem, at(1000, "idle"), nil, { commands = true }))), "work w4 s1 t10 t11 p2 p3 p4")
	local list, by = rows(mem, at(2000, "working"), nil, { tree = false })
	eq("no tree", keys(list), "work w3 s1 t10 t11")
	eq("the tab says its longest work", by.t11.time, "1m")
	list, by = rows(mem, at(3000, "waiting_input"), nil, { tree = false, needs = false })
	eq("and first what needs you", `{by.t11.badge} {tostring(by.t11.time)}`, "waiting nil")
	eq("needs turned off", keys(list), "s1 t10 t11")
end

do -- a group folds to its heading and keeps its count
	local s = snap(0, { tab(10, 1), tab(11, 2) }, { pane(1, 10, { alert = true }), pane(2, 11, { focused = true }) })
	local list, by = rows(model.memory(), s, { [tostring(model.NEED)] = true })
	eq("folded group", keys(list), "need s1 t10 t11")
	eq("folded group count", `{by.need.count} {by.need.folded}`, "1 true")
end

do -- links name the host once there are two, and folders by their last part
	local s = snap(0, { tab(10, 1, { focused = true }), tab(20, 2, { cwd = "C:\\Users\\Ann\\projects\\site", name = "loader" }) }, {
		pane(1, 10, { focused = true }),
		pane(2, 20, { alert = true, title = "C:\\Users\\Ann\\projects\\site" }),
	})
	s.sessions = {
		{ id = 1, name = "Default", current = true, locked = false, tabs = { 10 } },
		{ id = 7, name = "Default", current = false, locked = false, tabs = { 20 } },
	}
	s.hosts = {
		LOCAL,
		{ id = 1, name = "Ann@PC", kind = "remote", state = "connected", identity = { hops = { { user = "Ann" } } }, sessions = { 7 }, panes = {} },
	}
	local _, by = rows(model.memory(), s)
	eq("folder and host", `{by.n2.title} | {by.n2.under} | {by.n2.host}`, "loader | site | PC")
	s.tabs[2].name = nil
	_, by = rows(model.memory(), s)
	eq("an unnamed tab goes by its folder", `{by.n2.title} | {by.n2.sub}`, "site | ~\\projects\\site, PC")
end

-- -------------------------------------------------------------------- tree

do -- splits in layout order, floats last, parked panes left out
	local mem = model.memory()
	local tabs = { tab(10, 3, { panes = 3 }) }
	local panes = { pane(5, 10, { floating = true }), pane(4, 10), pane(3, 10, { focused = true }), pane(6, nil, { parked = true }) }
	local list, by = rows(mem, snap(0, tabs, panes))
	eq("tree order", keys(list), "s1 t10 p4 p3 p5")
	eq("last branch", tostring(by.p5.last) .. tostring(by.p3.last), "truenil")
	eq("focused pane", by.p3.on, true)
end

do -- folded and empty sessions
	local s = snap(0, { tab(10, 1) }, { pane(1, 10) })
	table.insert(s.sessions, { id = 2, name = "Empty", current = false, locked = false, tabs = {} })
	local list, by = rows(model.memory(), s, { ["1"] = true })
	eq("folded", keys(list), "s1 s2")
	eq("folded flag", by.s1.folded, true)
	eq("empty session", by.s2.count, 0)
end

do -- an alert shows even while its session is folded
	local s = snap(0, { tab(10, 1), tab(11, 2) }, { pane(1, 10, { alert = true }), pane(2, 11, { focused = true }) })
	eq("folded alert", keys((rows(model.memory(), s, { ["1"] = true }))), "need n1 s1")
end

-- ------------------------------------------------------------------- hosts

do -- hosts are named once there are two; sessions follow host order
	local s = snap(0, { tab(10, 1), tab(20, 2, { session = 7, cwd = "C:\\Users\\Ann\\repo" }) }, { pane(1, 10), pane(2, 20) })
	s.sessions = {
		{ id = 7, name = "Default", current = false, locked = false, tabs = { 20 } },
		{ id = 1, name = "Default", current = true, locked = false, tabs = { 10 } },
	}
	s.hosts = {
		LOCAL,
		{ id = 1, name = "win", kind = "remote", address = "Ann@win", state = "failed", current = false, sessions = { 7 }, panes = {} },
	}
	local list, by = rows(model.memory(), s)
	eq("one heading for a host and its only session", keys(list), "h0 t10 h1 t20")
	eq("it folds and counts that session", `{by.h0.session} {by.h0.count} {by.h1.session} {by.h1.count}`, "1 1 7 1")
	eq("a default name goes unsaid", by.h0.sub, nil)
	eq("retry", by.h1.retry, true)
	eq("no retry here", by.h0.retry, nil)
	eq("remote path, user unknown", by.t20.sub, "C:\\Users\\Ann\\repo")
end

do -- several sessions go under their host; a name you gave is said
	local s = snap(0, { tab(10, 1), tab(11, 2), tab(20, 3) }, { pane(1, 10), pane(2, 11), pane(3, 20) })
	s.sessions = {
		{ id = 1, name = "Default", current = true, locked = false, tabs = { 10 } },
		{ id = 2, name = "Work", current = false, locked = false, tabs = { 11 } },
		{ id = 7, name = "Games", current = false, locked = false, tabs = { 20 } },
	}
	local function host(id: number, name: string, sessions: { number }): any
		return { id = id, name = name, kind = if id == 0 then "local" else "remote", state = "connected", sessions = sessions, panes = {} }
	end
	s.hosts = { host(0, "mac", { 1, 2 }), host(1, "Ann@PC", { 7 }) }
	local list, by = rows(model.memory(), s, { ["7"] = true })
	eq("sessions under their host", keys(list), "h0 s1 t10 s2 t11 h1")
	eq("nested", tostring(by.s1.nested), "true")
	eq("nothing to fold on the host", by.h0.session, nil)
	eq("the only session's own name", by.h1.sub, "Games")
	eq("folded by its host's heading", by.h1.folded, true)
	eq("user left out", `{by.h1.title} {by.h1.full}`, "PC Ann@PC")

	s.hosts = { host(0, "mac", { 1, 2 }), host(1, "Ann@PC", { 7 }), host(2, "BB@PC", {}) }
	list, by = rows(model.memory(), s)
	eq("two users on one machine", `{by.h1.title} {by.h2.title}`, "Ann@PC BB@PC")
	eq("a host with no session", tostring(by.h2.session), "nil")

	s.hosts = { host(0, "mac", { 1, 2, 7 }) }
	list, by = rows(model.memory(), s)
	eq("one host goes unnamed", keys(list), "s1 t10 s2 t11 s7 t20")
	eq("its sessions are not nested", by.s1.nested, nil)
end

do -- a remote home goes by the user we are there; pane titles shorten too
	local function remote(user: string, cwd: string): (any, any)
		local t = tab(20, 2, { session = 7, cwd = cwd, title = cwd, name = "repo" })
		local s = snap(0, { t }, { pane(2, 20, { title = cwd }), pane(3, 20, { title = cwd .. "> dir" }) })
		s.sessions = { { id = 7, name = "Default", current = true, locked = false, tabs = { 20 } } }
		local hops = { { user = "me", host = "mac" }, { user = user, host = "box" } }
		s.hosts = {
			LOCAL,
			{ id = 1, name = "box", kind = "remote", state = "connected", identity = { hops = hops }, sessions = { 7 }, panes = {} },
		}
		local _, by = rows(model.memory(), s)
		return by.t20.sub, by
	end
	local sub, by = remote("Ann", "C:\\Users\\Ann\\source\\repos\\engine")
	eq("windows host", sub, "~\\source\\repos\\engine")
	eq("pane title that is a path", by.p2.title, "~\\source\\repos\\engine")
	eq("another user's folder", (remote("Ann", "C:\\Users\\BB\\x")), "C:\\Users\\BB\\x")
	eq("linux host", (remote("bob", "/home/bob/x")), "~/x")
	eq("mac host", (remote("bob", "/Users/bob/x")), "~/x")
	eq("root", (remote("root", "/root/x")), "~/x")
	eq("elsewhere", (remote("bob", "/srv/x")), "/srv/x")
end

-- ------------------------------------------------------------------- names

do
	local function sub(cwd: string, title: string, home: string?): any
		local s = snap(0, { tab(10, 1, { cwd = cwd, title = title }) }, { pane(1, 10) }, { home = home or "/Users/me" })
		local _, by = rows(model.memory(), s)
		return by.t10.sub
	end
	eq("home", sub("/Users/me", "x"), "~")
	eq("under home", sub("/Users/me/projects/a", "x"), "~/projects/a")
	eq("not under home", sub("/Users/me2/a", "x"), "/Users/me2/a")
	eq("said once", sub("/Users/me/a", "~/a"), nil)
	eq("case counts outside Windows", sub("/users/me/a", "x"), "/users/me/a")
	local win = "C:\\Users\\Ann"
	eq("windows home", sub("C:\\Users\\Ann", "x", win), "~")
	eq("under windows home", sub("C:\\Users\\Ann\\projects\\toolbox", "x", win), "~\\projects\\toolbox")
	eq("windows path with slashes, other case", sub("c:/users/ann/projects", "x", win), "~/projects")
	eq("not under windows home", sub("C:\\Users\\Ann2\\a", "x", win), "C:\\Users\\Ann2\\a")
	eq("korean user name", sub("C:\\Users\\고래\\a", "x", "C:\\Users\\고래"), "~\\a")
	eq("unknown directory", sub("", "x"), nil)
	local _, by = rows(model.memory(), snap(0, { tab(10, 1, { name = "작업", title = "zsh" }) }, { pane(1, 10) }))
	eq("given name wins", by.t10.title, "작업")
end

do -- omp Tern restored runs by its full path, cut at the space in it
	local mem = model.memory()
	local panes = {
		pane(1, 10, { program = "Application", kind = "agent" }),
		pane(2, 10, { program = "Application", kind = "agent" }),
		pane(3, 10, { program = [[C:\Users\Ann]], kind = "agent" }),
	}
	local agents = {
		{ pane = 1, state = "idle", omp_session_file = "/s.jsonl" },
		{ pane = 2, state = "idle" },
		{ pane = 3, state = "idle", running = { line = [[C:\Users\Ann Lee\omp.exe --restore C:\s.jsonl]] } },
	}
	local _, by = rows(mem, snap(0, { tab(10, 1) }, panes, { agents = agents }))
	eq("restored omp tab", by.t10.icon, "tile-omp")
	eq("restored omp pane", by.p1.icon, "tile-omp")
	eq("another agent", by.p2.icon, "tile-agent")
	eq("restored omp on Windows", by.p3.icon, "tile-omp")
	eq("another agent behind", by.t10.back, "tile-agent")
end

-- Tern's own cases for `<icon> <CODE>: <title>` (session/mark.rs).
eq("emoji", model.glyph("🧪 FLAKY: Fix flaky park tests"), "🧪")
eq("variation selector and digit", model.glyph("🗄️ Z3: Exclude z3"), "🗄️")
eq("nerd font glyph", model.glyph("\u{f0e7} BUN: Fix CPU"), "\u{f0e7}")
eq("eight chars", model.glyph("🧪🧪🧪🧪🧪🧪🧪🧪 EIGHT: x"), "🧪🧪🧪🧪🧪🧪🧪🧪")
eq("eight letters", model.glyph("🧪 FLAKIEST: fix it"), "🧪")
for _, title in
	{ "Fix: the parser", "🧪 Flaky: fix it", "🧪 FLAKINESS: fix it", "ab CD: no icon", "🧪🧪🧪🧪🧪🧪🧪🧪🧪 NINE: x", "🧪 FLAKY: ", "" }
do
	eq("no icon in " .. title, model.glyph(title), nil)
end

do -- a session's own icon goes on a blank tile, in front and behind
	local panes = { pane(1, 10, { title = "🧪 FLAKY: Fix" }), pane(2, 10, { title = "\u{f0e7} BUN: CPU" }) }
	local _, by = rows(model.memory(), snap(0, { tab(10, 1) }, panes))
	eq("front", by.t10.icon .. by.t10.glyph, "tile-blank🧪")
	eq("behind", by.t10.back .. by.t10.back_glyph, "tile-blank\u{f0e7}")
	eq("pane", by.p1.icon .. by.p1.glyph, "tile-blank🧪")
	_, by = rows(model.memory(), snap(0, { tab(10, 1) }, panes), nil, { icon_tiles = false })
	eq("no squares", `{by.t10.icon} {by.t10.glyph} {by.t10.back} {by.t10.back_glyph}`, "nil 🧪 nil nil")
	_, by = rows(model.memory(), snap(0, { tab(10, 1) }, { pane(1, 10, { program = "omp" }) }), nil, { icon_tiles = false })
	eq("a program's plain icon", by.t10.icon, "app-omp")
	local two = { pane(1, 10, { title = "🧪 FLAKY: Fix", program = "omp" }), pane(2, 10, { title = "🧪 FLAKY: Again" }) }
	local plain = snap(0, { tab(10, 1) }, two, { agents = { agent(1, "idle") } })
	_, by = rows(model.memory(), plain, nil, { icon_tiles = false })
	local hue = by.o1.hue
	eq("a session's color is the same on every row", hue ~= nil and hue == by.t10.hue and hue == by.p1.hue and hue == by.p2.hue, true)
	_, by = rows(model.memory(), plain, nil, { icon_tiles = false, icon_colors = false })
	eq("no colors", by.o1.hue, nil)
	_, by = rows(model.memory(), snap(0, { tab(10, 1) }, panes), nil, { icons = false })
	eq("no icons", `{by.t10.icon} {by.t10.glyph} {by.t10.back} {by.t10.back_glyph} {by.p1.icon} {by.p1.glyph}`, "nil nil nil nil nil nil")
end

eq("windows exe", model.tile("PWSH.EXE"), "tile-shell")
eq("agent without a name", model.tile("stty", "agent"), "tile-agent")
eq("unknown program", model.tile("frobnicate"), "tile-exec")
eq("file block", model.tile(nil, "file"), "tile-document")

if failures > 0 then
	error(`{failures} failed`, 0)
end
print("ok")
