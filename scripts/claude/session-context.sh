#!/usr/bin/env bash
# SessionStart hook (startup, resume, compact): puts FORK.md and the fork's own commits, with their
# subjects and the newest one's body, in front of Claude, so a new or compacted session knows where
# the work stands. Under 9 KB: past about 10 KB Claude Code keeps only a 2 KB preview inline.
set -uo pipefail
root=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$root" || exit 0
# The upstream branch the fork sits on: the newest release-x.y or main, whichever leaves fewer
# commits on top, so only the fork's own are listed.
release=
count=
for ref in $(git for-each-ref --sort=-v:refname --format='%(refname:short)' 'refs/remotes/origin/release-*' | head -1) origin/main; do
    n=$(git rev-list --count "$ref"..HEAD 2>/dev/null) || continue
    if [[ -z $count || $n -lt $count ]]; then release=$ref; count=$n; fi
done
base=$(git merge-base HEAD "${release:-origin/main}" 2>/dev/null)
{
echo "=== FORK.md (the fork's notes: keep it current) ==="
cat FORK.md 2>/dev/null || echo "(no FORK.md)"
echo
echo "=== Branch $(git branch --show-current) at $(git rev-parse --short HEAD); upstream base ${release:-origin/main} ($(git rev-parse --short "$base" 2>/dev/null)) ==="
echo "=== The fork's 15 newest commits on top of it, newest first (git log for bodies and older ones) ==="
git log -15 --format='%h %ad %s' --date=short "$base"..HEAD 2>/dev/null
older=$(( $(git rev-list --count "$base"..HEAD 2>/dev/null || echo 15) - 15 ))
(( older > 0 )) && echo "... and $older older: git log $(git rev-parse --short "$base" 2>/dev/null)..HEAD"
echo "=== The newest commit's body ==="
git log -1 --format='%b' HEAD | grep -v '^Co-Authored-By:' | head -20
echo "=== Uncommitted ==="
git status --short | head -20
} | head -c 9000 # Claude Code keeps hook output inline only up to about 10 KB
