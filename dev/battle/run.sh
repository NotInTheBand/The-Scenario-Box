#!/bin/sh
# Runs every test in dev/battle at the same time, each with a user folder of its own:
#   dev/battle/run.sh <Godot 4.7> [a part of a test's name]
here=$(cd "$(dirname "$0")" && pwd)
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
"$1" --headless --path "$here" --import >/dev/null 2>&1
for t in $(sed -n 's/^func \(test_[a-z_]*\).*/\1/p' "$here/main.gd" | grep -e "${2:-.}"); do
	mkdir "$dir/$t"
	HOME="$dir/$t" XDG_DATA_HOME="$dir/$t" "$1" --headless --path "$here" -- "$t" >"$dir/$t.log" 2>&1 || touch "$dir/$t.bad" &
done
wait
cat "$dir"/*.log | grep -v -e '^Godot Engine' -e '^$'
! ls "$dir"/*.bad >/dev/null 2>&1
