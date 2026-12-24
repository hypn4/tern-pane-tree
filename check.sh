#!/bin/sh
# Everything that can break when Tern updates, in one run: the API types, the
# row model and the list in a headless Tern. Writes nothing under plugin/,
# which a window that links it watches and reloads on any change.
# Needs `tern` and `luau` (brew install luau); fetches luau-lsp once.
set -eu
cd "$(dirname "$0")"

lsp=.tools/luau-lsp
if [ ! -x "$lsp" ]; then
	mkdir -p .tools
	curl -fsSL -o .tools/luau-lsp.zip \
		https://github.com/JohnnyMorganz/luau-lsp/releases/download/1.71.0/luau-lsp-macos.zip
	unzip -qo .tools/luau-lsp.zip -d .tools
	rm .tools/luau-lsp.zip
fi

out=$(mktemp -d)
# All of it takes some 7 seconds. After 10 something hangs, and that fails.
deadline=$(($(date +%s) + 10))

# play DIR SCENARIO...: runs them in a Tern without a window, with the copy of
# the plugin in DIR. Once: `tern plugin test` repeats all of it in a second
# theme, which changes nothing they look at.
play() {
	echo "plugins load \"$1\"" >"$out/load.txt"
	shift
	left=$((deadline - $(date +%s)))
	if [ "$left" -gt 0 ] && perl -e 'alarm shift; exec @ARGV' "$left" \
		tern shot "$@" --theme light --prelude "$out/load.txt" --out "$out/shots"; then
		return
	fi
	if [ "$(date +%s)" -ge "$deadline" ]; then
		echo "check.sh: not done after 10 seconds: something hangs" >&2
	fi
	return 1
}

# changed NAME FILE PATTERN REPLACEMENT: a copy of the plugin with that line
# of it changed.
changed() {
	cp -R plugin "$out/$1"
	sed "s/$3/$4/" "plugin/$2" >"$out/$1/$2"
	if cmp -s "plugin/$2" "$out/$1/$2"; then
		echo "check.sh: '$1' no longer changes $2: update its pattern" >&2
		exit 1
	fi
}

# broken NAME FILE PATTERN REPLACEMENT: with that line of the plugin broken,
# Tern's own tabs come back and no error repeats.
broken() {
	changed "$@"
	log=$(play "$out/$1" tests/failures 2>&1) || {
		echo "$log" >&2
		exit 1
	}
	case $log in *"plugin handler failed"*)
		echo "$log" >&2
		exit 1
		;;
	esac
	echo "falls back to Tern's tabs: $1"
}

tern --version
tern plugin types .tools >/dev/null
"$lsp" analyze --platform=standard --definitions=@tern=.tools/tern.d.luau \
	plugin/model.luau plugin/window.luau plugin/ui.luau
luau tests/model.test.luau
play "$PWD/plugin" tests
changed "two hosts" window.luau 'hosts = cx.hosts:list(),' 'hosts = require(".\/two-hosts")(cx),'
cp tests/hosts/two-hosts.luau "$out/two hosts/"
play "$out/two hosts" tests/hosts
broken "list crashes at once" ui.luau '	mount = function(ui, data)' '	mount = function(ui, data) error("broken")'
broken "list crashes later" ui.luau 'update = render,' 'update = function() error("broken") end,'
broken "no place for the list" window.luau 'slot = SLOT,' 'slot = "inline.lens", lens = "x", pane = 999999,'
echo "all checks passed"
