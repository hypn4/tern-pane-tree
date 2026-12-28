// node check.mjs: everything that can break when Tern updates, in one run: the
// API types, the row model and the list in a headless Tern. Writes nothing under
// plugin/, which a window that links it watches and reloads on any change.
// Needs `tern` and, on a Mac, `luau` (brew install luau); fetches luau-lsp
// once, and on Windows luau, too.

import { spawnSync } from "node:child_process";
import { cpSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const windows = process.platform === "win32";
process.chdir(fileURLToPath(new URL(".", import.meta.url)));

function fail(message) {
	console.error(`check.mjs: ${message}`);
	process.exit(1);
}

// Ends the check unless the program succeeds.
function run(program, args, stdout = "inherit") {
	const { status, error } = spawnSync(program, args, { stdio: ["inherit", stdout, "inherit"] });
	if (error) fail(error.message);
	if (status !== 0) process.exit(1);
}

// The path of a program from a release on GitHub, downloaded the first time.
async function fetched(file, release) {
	const path = join(".tools", file);
	if (!existsSync(path)) {
		mkdirSync(".tools", { recursive: true });
		const reply = await fetch(`https://github.com/${release}`);
		if (!reply.ok) fail(`${reply.url}: HTTP ${reply.status}`);
		const zip = join(".tools", "fetched.zip");
		writeFileSync(zip, Buffer.from(await reply.arrayBuffer()));
		// The systems' own tar reads zips. Another one on the PATH may not.
		const tar = windows ? join(process.env.SystemRoot, "System32", "tar.exe") : "/usr/bin/tar";
		run(tar, ["-xf", zip, "-C", ".tools", file]);
		rmSync(zip);
	}
	return path;
}

function scenarios(folder) {
	return readdirSync(folder).filter((name) => name.endsWith(".txt"));
}

const out = mkdtempSync(join(tmpdir(), "pane-tree-"));
// The folder whose plugin and scenarios are played.
let here = process.cwd();
let lsp;
let luau = "luau";
// All of it takes some 7 seconds, 10 the first time. After these something hangs,
// and that fails.
let limit = 20;
if (windows) {
	lsp = await fetched("luau-lsp.exe", "JohnnyMorganz/luau-lsp/releases/download/1.71.0/luau-lsp-win64.zip");
	luau = await fetched("luau.exe", "luau-lang/luau/releases/download/0.751/luau-windows.zip");
	// It takes some 40 there.
	limit = 180;
	// Direct3D 11, Tern's own choice, builds all shaders again in every run,
	// which can take 40 seconds.
	process.env.STENCIL_GPU_API ??= "vulkan,gl";
	// Tern keeps the plugin's options in the temporary folder, also for the next
	// scenario: `play` clears them in one of our own.
	process.env.TEMP = process.env.TMP = out;
	here = join(out, "windows");
	for (const folder of ["plugin", "tests"]) cpSync(folder, join(here, folder), { recursive: true });
	// PowerShell, which the panes run, starts no script without an extension: it
	// has Windows ask what to open it with.
	const omp = join(here, "tests", "fixtures", "omp");
	renameSync(omp, `${omp}.js`);
	writeFileSync(`${omp}.cmd`, '@node "%~dp0omp.js" %*\r\n');
	// A Tern without a window takes no Ctrl or Windows key there: Enter ends the
	// stand-in for omp, and the list switches by its command, not its key.
	for (const name of scenarios(join(here, "tests"))) {
		const path = join(here, "tests", name);
		const text = readFileSync(path, "utf8")
			.replaceAll("key ctrl+cmd+s", "plugins run plugin.pane-tree.toggle")
			.replaceAll("key ctrl+c", "key Enter\nfinished")
			.replaceAll("key Meta+", "key alt+");
		writeFileSync(path, text);
	}
} else {
	lsp = await fetched("luau-lsp", "JohnnyMorganz/luau-lsp/releases/download/1.71.0/luau-lsp-macos.zip");
}
const deadline = Date.now() + limit * 1000;

// Runs that folder of scenarios in a Tern without a window, with the copy of the
// plugin in `dir`. Once: `tern plugin test` repeats all of it in a second theme,
// which changes nothing they look at. What Tern says is shown, or with `quiet`
// returned unless it fails.
function play(dir, folder, quiet = false) {
	const load = join(out, "load.txt");
	writeFileSync(load, `plugins load ${JSON.stringify(dir)}\n`);
	let log = "";
	const runs = windows ? scenarios(join(here, folder)).map((name) => `${folder}/${name}`) : [folder];
	for (const scenario of runs) {
		rmSync(join(out, "tern-plugins-load"), { recursive: true, force: true });
		const args = ["shot", scenario, "--theme", "light", "--prelude", load, "--out", join(out, "shots")];
		const { status, error, stdout, stderr } = spawnSync("tern", args, {
			cwd: here,
			stdio: quiet ? "pipe" : "inherit",
			encoding: "utf8",
			timeout: Math.max(1, deadline - Date.now()),
			killSignal: "SIGKILL",
		});
		if (quiet) log += stdout + stderr;
		if (status !== 0) {
			process.stderr.write(log);
			fail(error?.code === "ETIMEDOUT" ? `not done after ${limit} seconds: something hangs` : (error?.message ?? `${scenario} failed`));
		}
	}
	return log;
}

// A copy of the plugin with that piece of a file replaced.
function changed(name, file, piece, replacement) {
	const dir = join(out, name);
	cpSync("plugin", dir, { recursive: true });
	const path = join(dir, file);
	const source = readFileSync(path, "utf8");
	if (!source.includes(piece)) fail(`'${name}' no longer changes ${file}: update what it replaces`);
	writeFileSync(path, source.replace(piece, () => replacement));
	return dir;
}

// With that piece of the plugin broken, Tern's own tabs come back and no error
// repeats.
function broken(name, file, piece, replacement) {
	const log = play(changed(name, file, piece, replacement), "tests/failures", true);
	if (log.includes("plugin handler failed")) {
		process.stderr.write(log);
		fail(`'${name}' repeats its error`);
	}
	console.log(`falls back to Tern's tabs: ${name}`);
}

run("tern", ["--version"]);
run("tern", ["plugin", "types", ".tools"], "ignore");
run(lsp, ["analyze", "--platform=standard", "--definitions=@tern=.tools/tern.d.luau", "plugin/model.luau", "plugin/window.luau", "plugin/ui.luau"]);
run(luau, ["tests/model.test.luau"]);
play(join(here, "plugin"), "tests");
const twoHosts = changed("two hosts", "window.luau", "hosts = cx.hosts:list(),", 'hosts = require("./two-hosts")(cx),');
cpSync("tests/hosts/two-hosts.luau", join(twoHosts, "two-hosts.luau"));
play(twoHosts, "tests/hosts");
play(changed("list held up", "ui.luau", "update = render,", "update = function() while true do end end,"), "tests/stalls", true);
console.log("comes back after Tern took it down: list held up");
broken("list crashes at once", "ui.luau", "\tmount = function(ui, data)", '\tmount = function(ui, data) error("broken")');
broken("list crashes later", "ui.luau", "update = render,", 'update = function() error("broken") end,');
broken("no place for the list", "window.luau", "slot = SLOT,", 'slot = "inline.lens", lens = "x", pane = 999999,');
// Shells that are still closing hold their folder for a moment on Windows.
rmSync(out, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 });
console.log("all checks passed");
