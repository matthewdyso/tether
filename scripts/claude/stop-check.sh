#!/usr/bin/env bash
# Stop hook: when the fork has commits newer than FORK.md's last update and FORK.md isn't being
# edited, asks Claude once to bring FORK.md up to date before it stops.
set -uo pipefail
input=$(cat)
# Asked already in this stop: let it stop, so this never loops.
[[ $(jq -r '.stop_hook_active // false' <<<"$input") == true ]] && exit 0
root=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$root" || exit 0
[[ -f FORK.md ]] || exit 0
git diff --quiet HEAD -- FORK.md || exit 0 # being updated now
notes=$(git log -1 --format=%ct -- FORK.md)
head=$(git log -1 --format=%ct HEAD)
[[ -n $notes && $head -gt $notes ]] || exit 0
newer=$(git log --format='%h %s' "$(git log -1 --format=%H -- FORK.md)"..HEAD | head -10)
jq -n --arg newer "$newer" '{decision: "block", reason: ("FORK.md is older than these commits:\n" + $newer + "\nUpdate its \"Where things stand\", \"Decisions\", \"Tested on devices\" and \"Next\" sections, and commit it, before stopping. If nothing there changes, say so and stop.")}'
