--!strict
-- The list as data: what Tern reports, turned into the rows the sidebar
-- shows. Nothing here touches `tern`, so `luau tests/model.test.luau` runs it.

local model = {}

export type Result = "done" | "failed"
export type Tone = "failed" | "waiting" | "alert" | "done"

export type Pane = {
	pane: number,
	tab: number?,
	title: string,
	cwd: string?,
	program: string?,
	kind: string?,
	busy: boolean?,
	alert: boolean?,
	focused: boolean?,
	parked: boolean?,
	running: { line: string, ms: number }?,
}
export type Tab = { id: number, name: string?, title: string, cwd: string?, pane: number }
export type Session = { id: number, name: string, current: boolean, tabs: { number } }
export type Agent = {
	pane: number,
	state: string,
	omp_session_file: string?,
	running: { line: string }?,
	command: string?,
}
export type Tree = { pane: number?, [number]: Tree }
export type Layout = { root: Tree, floats: { { pane: number } } }
export type Host = {
	id: number,
	name: string,
	kind: string,
	state: string,
	sessions: { number },
	-- Who we are on it: the last hop's user.
	identity: { hops: { { user: string? } }? }?,
}

export type Snapshot = {
	now: number,
	home: string?,
	sessions: { Session },
	tabs: { Tab },
	panes: { Pane },
	agents: { Agent },
	layouts: { [number]: Layout },
	hosts: { Host },
}

export type Row = {
	key: string,
	-- `group` heads the panes that need you or work, `link` is one of them.
	kind: "group" | "link" | "host" | "session" | "tab" | "pane",
	id: number,
	title: string,
	-- The rest of its tooltip; on a host's heading, its session's name.
	sub: string?,
	icon: string?,
	-- The session's own icon, drawn on the (blank) tile.
	glyph: string?,
	-- The color of an icon without its square.
	hue: string?,
	-- A split tab's second icon, peeking out from behind the first.
	back: string?,
	back_glyph: string?,
	on: boolean?,
	last: boolean?,
	badge: Tone?,
	time: string?,
	tab: number?,
	busy: boolean?,
	tab_busy: boolean?,
	-- What goes under the title: a tab's folder or command; for a link the other
	-- one of its tab's and its session's names, and its host, when there are
	-- several, on a line `apart` from that.
	under: string?,
	host: string?,
	apart: boolean?,
	-- An open omp's small row, and what that omp is doing.
	thin: boolean?,
	doing: ("working" | "waiting" | "idle")?,
	-- The session a heading folds and opens tabs in: a host's own when it has
	-- just the one, a group's stand-in (`NEED`, `WORK`).
	session: number?,
	count: number?,
	folded: boolean?,
	-- Under its host's heading.
	nested: boolean?,
	-- A host's whole name, and how its connection is.
	full: string?,
	state: string?,
	retry: boolean?,
}

-- A row at the top of the list, with what it sorts by.
type Link = { row: Row, by: number }

-- When a pane's work started; `exact` is false when it ran before we looked.
type Clock = { start: number, exact: boolean }
-- How a pane's last work ended, until its alert is seen.
type Outcome = { result: Result, at: number, armed: boolean }
-- What the last look saw of a pane: the command it sat idle in, if any.
type Seen = { idle: string? }

export type Memory = {
	clocks: { [number]: Clock },
	outcomes: { [number]: Outcome },
	seen: { [number]: Seen },
}
-- What a reload keeps of it, for a pane at work or one whose work ended. The
-- times are ages: the next run's clock may count from elsewhere.
type Kept = { pane: number, age: number, exact: boolean?, result: Result?, armed: boolean? }
export type Saved = { at: number, panes: { Kept } }

-- The longest a reload takes, in seconds. In a longer break a turn can end and
-- the next begin unseen.
local RELOAD_S = 10
-- How long an outcome waits for its alert: the event can come first.
local ALERT_GRACE_MS = 2000

-- The most pressing first.
local RANK: { [Tone]: number } = { waiting = 1, failed = 2, alert = 3, done = 4 }

-- What the groups are folded by, among the sessions: no session has these ids.
model.NEED = -1
model.WORK = -2
model.OMP = -3

-- What the list's menu turns on and off, by the part of the list it is about,
-- in its order. `on` is how it starts. The catalogs in locales/ have its label
-- under `text`; what shows a part as a whole has none and goes by the part's.
export type Option = { key: string, part: string, text: string?, on: boolean }
model.PARTS = { "need", "work", "omp", "tab", "icon" }
model.OPTIONS = {} :: { Option }

local function option(part: string, key: string, text: string?, off: boolean?)
	table.insert(model.OPTIONS, { key = key, part = part, text = text, on = not off })
end
-- The groups' rows are made alike, so every group has the same options.
for _, group in { "need", "work", "omp" } do
	option(group, group .. "s")
	for _, detail in { "tabs", "names", "hosts", "host_lines", "states" } do
		option(group, `{group}_{detail}`, detail)
	end
end
option("work", "commands", "commands", true)
option("tab", "tab_folders", "folders")
option("tab", "tab_states", "states")
option("tab", "tree", "tree")
option("icon", "icons")
option("icon", "icon_tiles", "tiles")
option("icon", "icon_colors", "colors")
option("icon", "name_icons", "name_icons")

-- Every option's state, given the ones that were changed.
function model.options(changed: { [string]: boolean }): { [string]: boolean }
	local out = {}
	for _, option in model.OPTIONS do
		local set = changed[option.key]
		out[option.key] = if set == nil then option.on else set
	end
	return out
end

-- Agents that report their turns also when typed at a shell, where
-- `cx.agents` doesn't list them.
local AGENTS: { [string]: string } = {
	omp = "tile-omp",
	claude = "tile-claude",
	codex = "tile-codex",
	gemini = "tile-gemini",
	copilot = "tile-copilot",
	opencode = "tile-opencode",
	hermes = "tile-hermes",
	["cursor-agent"] = "tile-cursor-agent",
	agy = "tile-antigravity",
	aider = "tile-agent",
	amp = "tile-agent",
	goose = "tile-agent",
}

local NAMES: { [string]: string } = {
	["tile-shell"] = "zsh bash fish sh nu pwsh powershell cmd elvish xonsh",
	["tile-vim"] = "nvim vim vi",
	["tile-helix"] = "hx helix",
	["tile-emacs"] = "emacs emacsclient",
	["tile-editor"] = "nano micro kak",
	["tile-btop"] = "btop",
	["tile-htop"] = "htop",
	["tile-top"] = "top",
	["tile-git"] = "git gh tig jj",
	["tile-lazygit"] = "lazygit gitui",
	["tile-cargo"] = "cargo rustc bacon",
	["tile-node"] = "node npm npx pnpm yarn vite tsx",
	["tile-bun"] = "bun bunx",
	["tile-deno"] = "deno",
	["tile-python"] = "python python3 pip uv uvx pytest ipython",
	["tile-ruby"] = "ruby irb bundle rake",
	["tile-java"] = "java javac kotlin",
	["tile-docker"] = "docker podman docker-compose",
	["tile-go"] = "go",
	["tile-lua"] = "lua luajit luau",
	["tile-php"] = "php composer",
	["tile-swift"] = "swift swiftc",
	["tile-zig"] = "zig",
	["tile-kubernetes"] = "kubectl helm",
	["tile-terraform"] = "terraform tofu",
	["tile-nix"] = "nix nix-shell",
	["tile-packages"] = "brew apt dnf pacman winget scoop choco",
	["tile-tmux"] = "tmux zellij screen",
	["tile-make"] = "make just",
	["tile-build"] = "xmake cmake ninja gradle msbuild dotnet bazel xcodebuild",
	["tile-ssh"] = "ssh mosh sftp",
	["tile-pager"] = "less man bat",
	["tile-database"] = "psql mysql sqlite3 redis-cli duckdb",
}
local PROGRAMS: { [string]: string } = {}
for tile, names in NAMES do
	for name in string.gmatch(names, "%S+") do
		PROGRAMS[name] = tile
	end
end

-- Blocks that run no program, by `PaneInfo.kind`.
local KINDS: { [string]: string } = {
	agent = "tile-agent",
	browser = "globe",
	file = "tile-document",
	git = "tile-git",
	database = "tile-database",
	notebook = "tile-python",
	board = "tile-board",
	procs = "tile-monitor",
	profile = "tile-monitor",
	screen = "tile-screen",
	workplane = "tile-workplane",
}

-- What stands for a tile without its square: the symbol Tern itself shows for
-- the program where a tile would stand out, and the tile's main color, unless
-- it is black, white or gray. The shell's is black, too: its color is ours.
local PLAIN: { [string]: { string } } = {
	globe = { "globe", "sky" },
	["tile-shell"] = { "terminal", "teal" },
	["tile-omp"] = { "app-omp", "sky" },
	["tile-claude"] = { "app-claude", "coral" },
	["tile-codex"] = { "app-codex" },
	["tile-gemini"] = { "mi-gemini-ai", "blue" },
	["tile-copilot"] = { "mi-copilot" },
	["tile-opencode"] = { "provider-opencode" },
	["tile-hermes"] = { "app-hermes", "yellow" },
	["tile-cursor-agent"] = { "mi-cursor" },
	["tile-antigravity"] = { "sparkle", "violet" },
	["tile-agent"] = { "sparkle", "violet" },
	["tile-vim"] = { "app-vim", "green" },
	["tile-helix"] = { "app-helix", "violet" },
	["tile-emacs"] = { "pen", "violet" },
	["tile-editor"] = { "pen", "yellow" },
	["tile-btop"] = { "app-btop", "green" },
	["tile-htop"] = { "app-htop", "green" },
	["tile-top"] = { "activity" },
	["tile-monitor"] = { "activity", "sky" },
	["tile-git"] = { "branch", "coral" },
	["tile-lazygit"] = { "branch", "yellow" },
	["tile-cargo"] = { "app-rust", "orange" },
	["tile-node"] = { "app-node", "green" },
	["tile-bun"] = { "app-bun", "orange" },
	["tile-deno"] = { "app-deno" },
	["tile-python"] = { "app-python", "blue" },
	["tile-ruby"] = { "app-ruby", "coral" },
	["tile-java"] = { "app-java", "orange" },
	["tile-docker"] = { "app-docker", "sky" },
	["tile-go"] = { "app-go", "cyan" },
	["tile-lua"] = { "mi-lua", "blue" },
	["tile-php"] = { "mi-php", "violet" },
	["tile-swift"] = { "mi-swift", "coral" },
	["tile-zig"] = { "mi-zig", "orange" },
	["tile-kubernetes"] = { "mi-kubernetes", "blue" },
	["tile-terraform"] = { "mi-terraform", "violet" },
	["tile-ssh"] = { "server", "blue" },
	["tile-nix"] = { "mi-nix", "sky" },
	["tile-packages"] = { "box", "orange" },
	["tile-tmux"] = { "columns", "green" },
	["tile-make"] = { "app-hammer" },
	["tile-build"] = { "app-hammer", "orange" },
	["tile-pager"] = { "doc", "orange" },
	["tile-document"] = { "doc" },
	["tile-database"] = { "database", "blue" },
	["tile-board"] = { "kanban" },
	["tile-screen"] = { "monitor" },
	["tile-workplane"] = { "diagram" },
}

-- The colors of the sessions' own icons: all but the ones a status has.
local HUES = { "sky", "blue", "violet", "magenta", "pink", "yellow", "cyan", "teal" }

-- What Tern calls a session nobody named.
local UNNAMED = "Default"

local RETRYABLE: { [string]: boolean } = { failed = true, stalled = true, reconnecting = true }

-- A program's name alone. Tern cuts its folders off at a `/`, so those of a
-- Windows host are still there.
local function command(program: string?): string
	local file = string.match(string.lower(program or ""), "[^/\\]*$") :: string
	return (string.gsub(file, "%.exe$", ""))
end

-- Whether `line` runs omp by its path on Windows, spaces, quotes and all. That
-- path has no other colon than its drive's.
local function runs_omp(line: string?): boolean
	return line ~= nil and string.find(string.lower(line), "^[&^%s'\"]*%a:[^:]-[/\\]omp%.exe") ~= nil
end

function model.tile(program: string?, kind: string?): string
	local name = command(program)
	return AGENTS[name] or KINDS[kind or ""] or PROGRAMS[name] or "tile-exec"
end

function model.plain(tile: string): (string, string?)
	local plain = PLAIN[tile] or { "terminal" }
	return plain[1], plain[2]
end

-- The color of a session's own icon, by the code in its title: the same on
-- every row it has. Any numbers would do; these spread the codes evenly.
function model.hue(title: string): string
	local sum = 0
	for _, byte in { string.byte(string.match(title, "^%S+ ([%u%d]+):") or "", 1, -1) } do
		sum = (sum * 105 + byte) % 1021
	end
	return HUES[sum % #HUES + 1]
end

-- The icon of a title in the form omp names its sessions, `<icon> <CODE>:
-- <title>`, by Tern's rule: 1-8 characters, none ASCII, before a code of 1-8
-- capitals or digits.
function model.glyph(title: string): string?
	local icon, code = string.match(title, "^([\128-\255]+) ([%u%d]+): .*%S")
	if icon == nil or code == nil or #code > 8 or (utf8.len(icon) or 9) > 8 then
		return nil
	end
	return icon
end

-- `14s`, `4m`, `1h 3m`, as the phone app writes a running row's time; `+`
-- when it ran for longer than we know.
function model.clock(ms: number, at_least: boolean?): string
	local s = math.max(0, ms) // 1000
	local text
	if s < 60 then
		text = `{s}s`
	elseif s < 3600 then
		text = `{s // 60}m`
	elseif s // 60 % 60 == 0 then
		text = `{s // 3600}h`
	else
		text = `{s // 3600}h {s // 60 % 60}m`
	end
	return if at_least then text .. "+" else text
end

function model.memory(): Memory
	return { clocks = {}, outcomes = {}, seen = {} }
end

-- A pane this window just opened: nothing ran in it before.
function model.created(mem: Memory, pane: number)
	mem.seen[pane] = {}
end

function model.finished(mem: Memory, pane: number, result: Result, now: number)
	mem.outcomes[pane] = { result = result, at = now, armed = false }
end

-- Tern reloads the plugin as a new one: `save` is what this one knows, for
-- `restore` in the next. `date` is in seconds, on the system's clock.
function model.save(mem: Memory, now: number, date: number): Saved
	local panes: { Kept } = {}
	for id, clock in mem.clocks do
		table.insert(panes, { pane = id, age = now - clock.start, exact = clock.exact })
	end
	for id, o in mem.outcomes do
		table.insert(panes, { pane = id, age = now - o.at, result = o.result, armed = o.armed })
	end
	return { at = date, panes = panes }
end

function model.restore(saved: Saved?, now: number, date: number): Memory
	local mem = model.memory()
	if saved and date - saved.at <= RELOAD_S then
		for _, p in saved.panes do
			if p.result then
				mem.outcomes[p.pane] = { result = p.result, at = now - p.age, armed = p.armed == true }
			else
				mem.clocks[p.pane] = { start = now - p.age, exact = p.exact == true }
			end
		end
	end
	return mem
end

local function states(snap: Snapshot): { [number]: string }
	local out = {}
	for _, a in snap.agents do
		out[a.pane] = a.state
	end
	return out
end

-- Brings the clocks and outcomes up to `snap`. Run it once per look, before
-- `rows`.
function model.observe(mem: Memory, snap: Snapshot)
	local state = states(snap)
	local clocks: { [number]: Clock } = {}
	local outcomes: { [number]: Outcome } = {}
	local seen: { [number]: Seen } = {}
	for _, p in snap.panes do
		local id, run = p.pane, p.running
		local before = mem.seen[id]
		local agent = state[id]
		local active = agent ~= "exited" and (p.busy == true or agent == "working" or agent == "waiting_input")
		if active then
			-- A program that sat idle in this very command reports its own
			-- turns: the command's time is not the turn's.
			local turns = agent ~= nil
				or AGENTS[command(p.program)] ~= nil
				or (run ~= nil and before ~= nil and before.idle == run.line)
			if run and not turns then
				clocks[id] = { start = snap.now - run.ms, exact = true }
			else
				clocks[id] = mem.clocks[id] or { start = snap.now, exact = before ~= nil }
			end
		else
			local o = mem.outcomes[id]
			if o and p.alert then
				o.armed = true
				outcomes[id] = o
			elseif o and not o.armed and snap.now - o.at <= ALERT_GRACE_MS then
				outcomes[id] = o
			end
		end
		seen[id] = {
			idle = if run == nil then nil elseif active then before and before.idle else run.line,
		}
	end
	mem.clocks, mem.outcomes, mem.seen = clocks, outcomes, seen
end

-- Windows takes either slash and any case for the same folder.
local function windows_path(path: string): string
	return (string.gsub(string.lower(path), "/", "\\"))
end

local function tilde(path: string, home: string?): string
	if home == nil or home == "" then
		return path
	end
	local windows = string.find(home, "^%a:") ~= nil
	local head, rest = string.sub(path, 1, #home), string.sub(path, #home + 1)
	local same = if windows then windows_path(head) == windows_path(home) else head == home
	if same and (rest == "" or string.find(rest, if windows then "^[/\\]" else "^/")) then
		return "~" .. rest
	end
	return path
end

-- The folder a title names when it is a path, as shells title themselves.
local function folder(title: string): string
	if string.find(title, "^[~/]") or string.find(title, "^%a:[/\\]") then
		return string.match(title, "([^/\\]+)[/\\]*$") or title
	end
	return title
end

-- Where home is on `host` for a path there. A remote host tells who we are
-- on it but not where home is, so it is the system's usual place for that name.
local function home_on(host: Host, path: string, home: string?): string?
	if host.kind == "local" then
		return home
	end
	local hops = host.identity and host.identity.hops
	local user = hops and #hops > 0 and hops[#hops].user
	if not user or user == "" then
		return nil
	end
	local drive = string.match(path, "^%a:")
	if drive then
		return `{drive}\\Users\\{user}`
	elseif user == "root" then
		return "/root"
	end
	return if string.sub(path, 1, 6) == "/home/" then "/home/" .. user else "/Users/" .. user
end

-- The panes of a tab in reading order, floats last.
local function leaves(layout: Layout?): { number }
	local out = {}
	local function walk(node: Tree?)
		if node == nil then
			return
		elseif node.pane then
			table.insert(out, node.pane)
		else
			walk(node[1])
			walk(node[2])
		end
	end
	if layout then
		walk(layout.root)
		for _, float in layout.floats do
			table.insert(out, float.pane)
		end
	end
	return out
end

-- Hosts without the user (`Ann@PC` is `PC`), where that still tells them apart.
local function host_names(hosts: { Host }): { string }
	local names: { string } = {}
	local count: { [string]: number } = {}
	for at, host in hosts do
		local name = string.match(host.name, "@([^@]+)$") or host.name
		names[at] = name
		count[name] = (count[name] or 0) + 1
	end
	for at, host in hosts do
		if count[names[at]] > 1 then
			names[at] = host.name
		end
	end
	return names
end

function model.rows(
	mem: Memory,
	snap: Snapshot,
	folded: { [string]: boolean },
	changed: { [string]: boolean }
): { Row }
	local options = model.options(changed)
	local state = states(snap)
	local panes: { [number]: Pane } = {}
	for _, p in snap.panes do
		panes[p.pane] = p
	end
	local tabs: { [number]: Tab } = {}
	for _, t in snap.tabs do
		tabs[t.id] = t
	end

	-- Restored omp runs by a path whose spaces cut its name short: its
	-- session file tells it, or its whole line on a Windows host, whose
	-- session files Tern drops on a Mac. An omp that Tern opened itself, not a
	-- shell, has that line as its command.
	local omp: { [number]: boolean } = {}
	for _, a in snap.agents do
		omp[a.pane] = a.omp_session_file ~= nil or runs_omp(a.running and a.running.line) or runs_omp(a.command)
	end
	-- Whether omp is open in `p`, resting or not.
	local function open_omp(p: Pane): boolean
		local s = state[p.pane]
		return s ~= nil and s ~= "exited" and (omp[p.pane] or command(p.program) == "omp")
	end
	-- A session's name, without its own icon in front where that is turned off.
	local function name(title: string): string
		if options.name_icons or model.glyph(title) == nil then
			return title
		end
		return (string.gsub(title, "^[\128-\255]+ ", ""))
	end
	-- An icon and the session's own on it, which stands alone without squares.
	local function icon(p: Pane?): (string?, string?, string?)
		if not options.icons then
			return nil, nil, nil
		end
		local glyph = p and model.glyph(p.title)
		local tile = "tile-shell"
		if glyph then
			tile = "tile-blank"
		elseif p then
			tile = if omp[p.pane] then AGENTS.omp else model.tile(p.program, p.kind)
		end
		if options.icon_tiles then
			return tile, glyph, nil
		end
		local plain: string?, hue = model.plain(tile)
		if p and glyph then
			plain, hue = nil, model.hue(p.title)
		end
		return plain, glyph, if options.icon_colors then hue else nil
	end

	local function badge(p: Pane): Tone?
		local outcome = mem.outcomes[p.pane]
		if p.alert and outcome and outcome.result == "failed" then
			return "failed"
		elseif state[p.pane] == "waiting_input" then
			return "waiting"
		elseif p.alert then
			return if outcome then outcome.result else "alert"
		end
		return nil
	end

	local function elapsed(clock: Clock): string
		return model.clock(snap.now - clock.start, not clock.exact)
	end
	local function time(p: Pane): string?
		local clock = mem.clocks[p.pane]
		return if clock and badge(p) == nil then elapsed(clock) else nil
	end

	-- The panes that need you, those at work and every open omp, each with what
	-- it sorts by.
	local needs: { Link } = {}
	local works: { Link } = {}
	local omps: { Link } = {}

	-- A tab's row and its panes' under it. `place` names the host when there
	-- are several.
	local function tab_rows(t: Tab, host: Host, place: string?): { Row }
		local function short(path: string): string
			return tilde(path, home_on(host, path, snap.home))
		end
		local list: { Pane } = {}
		for _, id in leaves(snap.layouts[t.id]) do
			local p = panes[id]
			if p then
				table.insert(list, p)
			end
		end
		local shown, busy = false, false
		for _, p in list do
			shown = shown or p.focused == true
			busy = busy or mem.clocks[p.pane] ~= nil
		end

		local split = #list > 1
		local lead = panes[t.pane] or list[1]
		local title = t.name or name(short(t.title))
		local run = lead and lead.running
		local sub: string? = if lead and lead.busy and run and state[lead.pane] == nil and not AGENTS[command(lead.program)]
			then run.line
			else short(t.cwd or "")
		if sub == "" or sub == title then
			sub = nil
		end

		local front, glyph, hue = icon(lead)
		-- Only squares can peek out from behind each other.
		local back: string?, back_glyph: string? = nil, nil
		for _, p in list do
			if options.icon_tiles and back == nil and lead and p.pane ~= lead.pane then
				back, back_glyph = icon(p)
			end
		end
		-- What the tab says itself: its only pane's status, or with the panes
		-- left out their most pressing badge, else their longest work.
		local said, since = nil :: Pane?, nil :: Pane?
		if options.tab_states and not (split and options.tree) then
			for _, p in list do
				local tone, clock = badge(p), mem.clocks[p.pane]
				local best = said and badge(said)
				if tone and (best == nil or RANK[tone] < RANK[best]) then
					said = p
				elseif clock and (since == nil or clock.start < mem.clocks[since.pane].start) then
					since = p
				end
			end
		end
		local head: Row = {
			key = "t" .. t.id,
			kind = "tab",
			id = t.id,
			tab = t.id,
			title = title,
			sub = sub,
			under = if options.tab_folders then sub else nil,
			icon = front,
			glyph = glyph,
			hue = hue,
			back = back,
			back_glyph = back_glyph,
			on = shown or nil,
			busy = busy or nil,
			tab_busy = busy or nil,
			badge = if said then badge(said) else nil,
			time = if since and not said then time(since) else nil,
		}
		local out = { head }
		if split and options.tree then
			for i, p in list do
				local face, own, tint = icon(p)
				local row: Row = {
					key = "p" .. p.pane,
					kind = "pane",
					id = p.pane,
					tab = t.id,
					title = name(short(p.title)),
					icon = face,
					glyph = own,
					hue = tint,
					on = p.focused or nil,
					last = i == #list or nil,
					busy = mem.clocks[p.pane] ~= nil or nil,
					tab_busy = busy or nil,
					badge = if options.tab_states then badge(p) else nil,
					time = if options.tab_states then time(p) else nil,
				}
				table.insert(out, row)
			end
		end

		-- A row at the top that opens `p`: the same in every group, less what the
		-- group's own options leave out.
		local where = t.name or short(t.cwd or "")
		local function link(group: string, p: Pane): Row
			local function wants(detail: string): boolean
				return options[`{group}_{detail}`]
			end
			-- An omp that hasn't named its session yet goes by its tab alone.
			local session: string? = folder(name(short(p.title)))
			if where ~= "" and open_omp(p) and model.glyph(p.title) == nil then
				session = nil
			end
			-- The name its tab was given, over the session's. A tab without one
			-- goes by its session's, over its folder.
			local head, other = where, session
			if t.name == nil or not wants("tabs") then
				head, other = session or t.name or folder(where), where
			end
			if other == head or other == "" then
				other = nil
			end
			local face, own, tint = icon(p)
			local row: Row = {
				key = string.sub(group, 1, 1) .. p.pane,
				kind = "link",
				id = p.pane,
				tab = t.id,
				title = head,
				sub = if other and place then `{other}, {place}` else other or place,
				under = if wants("names") then other else nil,
				host = if wants("hosts") then place else nil,
				icon = face,
				glyph = own,
				hue = tint,
				busy = mem.clocks[p.pane] ~= nil or nil,
				tab_busy = busy or nil,
				badge = if wants("states") then badge(p) else nil,
				time = if wants("states") then time(p) else nil,
			}
			row.apart = (wants("host_lines") and row.under ~= nil and row.host ~= nil) or nil
			return row
		end
		for _, p in list do
			local tone, clock = badge(p), mem.clocks[p.pane]
			local agent = state[p.pane] ~= nil or AGENTS[command(p.program)] ~= nil
			-- The shown tab is seen. Servers and builds run for as long as they
			-- like: they count as work only when asked for.
			local need = options.needs and tone ~= nil and not shown
			local work = options.works and tone == nil and clock ~= nil and (agent or options.commands)
			if need and tone then
				table.insert(needs, { row = link("need", p), by = RANK[tone] })
			elseif work and clock then
				table.insert(works, { row = link("work", p), by = clock.start })
			end
			if options.omps and open_omp(p) then
				local row = link("omp", p)
				row.thin = true
				row.on = p.focused or nil
				if options.omp_states then
					if state[p.pane] == "waiting_input" then
						row.doing = "waiting"
					elseif clock then
						-- Also when a bell has it on alert.
						row.doing, row.badge, row.time = "working", nil, elapsed(clock)
					else
						row.doing = "idle"
					end
				end
				table.insert(omps, { row = row, by = 0 })
			end
		end
		return out
	end

	local owner: { [number]: number } = {}
	for at, host in snap.hosts do
		for _, id in host.sessions do
			owner[id] = at
		end
	end

	local rest: { Row } = {}
	local names = host_names(snap.hosts)
	local several = #snap.hosts > 1
	for at, host in snap.hosts do
		local own: { Session } = {}
		for _, session in snap.sessions do
			if (owner[session.id] or 1) == at then
				table.insert(own, session)
			end
		end
		-- A host with one session needs one heading for both.
		local merged = several and #own == 1
		if several then
			local row: Row = {
				key = "h" .. host.id,
				kind = "host",
				id = host.id,
				title = names[at],
				full = host.name,
				state = host.state,
				retry = (host.kind == "remote" and RETRYABLE[host.state]) or nil,
			}
			if merged then
				local session = own[1]
				row.sub = if session.name ~= UNNAMED then session.name else nil
				row.session = session.id
				row.count = #session.tabs
				row.folded = folded[tostring(session.id)] or nil
			end
			table.insert(rest, row)
		end
		for _, session in own do
			local closed = folded[tostring(session.id)] == true
			if not merged then
				local row: Row = {
					key = "s" .. session.id,
					kind = "session",
					id = session.id,
					title = session.name,
					on = session.current or nil,
					session = session.id,
					count = #session.tabs,
					folded = closed or nil,
					nested = several or nil,
					state = host.state,
				}
				table.insert(rest, row)
			end
			for _, id in session.tabs do
				local t = tabs[id]
				if t == nil then
					continue
				end
				local list = tab_rows(t, host, if several then names[at] else nil)
				if not closed then
					table.move(list, 1, #list, #rest + 1, rest)
				end
			end
		end
	end

	local top: { Row } = {}
	-- Its title is its key, for window.luau to put in Tern's language.
	local function group(key: string, id: number, links: { Link })
		if #links == 0 then
			return
		end
		local order: { [Link]: number } = {}
		for i, link in links do
			order[link] = i
		end
		table.sort(links, function(a: Link, b: Link)
			return if a.by ~= b.by then a.by < b.by else order[a] < order[b]
		end)
		local closed = folded[tostring(id)] == true
		local head: Row = {
			key = key,
			kind = "group",
			id = id,
			title = key,
			session = id,
			count = #links,
			folded = closed or nil,
		}
		table.insert(top, head)
		if not closed then
			for _, link in links do
				table.insert(top, link.row)
			end
		end
	end
	group("need", model.NEED, needs)
	group("work", model.WORK, works)
	group("omp", model.OMP, omps)
	table.move(rest, 1, #rest, #top + 1, top)
	return top
end

return model
