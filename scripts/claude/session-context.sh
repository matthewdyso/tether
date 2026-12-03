#!/usr/bin/env bash
# SessionStart hook (startup, resume, compact): puts FORK.md and the fork's own commits, with their
# bodies, in front of Claude, so a new or compacted session knows where the work stands.
set -uo pipefail
root=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$root" || exit 0
release=$(git for-each-ref --sort=-v:refname --format='%(refname:short)' 'refs/remotes/origin/release-*' | head -1)
base=$(git merge-base HEAD "${release:-origin/main}" 2>/dev/null)
echo "=== FORK.md (the fork's notes: keep it current) ==="
cat FORK.md 2>/dev/null || echo "(no FORK.md)"
echo
echo "=== Branch $(git branch --show-current) at $(git rev-parse --short HEAD); upstream base ${release:-origin/main} ($(git rev-parse --short "$base" 2>/dev/null)) ==="
echo "=== The fork's commits on top of it, newest first ==="
git log --format='--- %h %ad %s%n%b' --date=short "$base"..HEAD 2>/dev/null | grep -v '^Co-Authored-By:'
echo "=== Uncommitted ==="
git status --short
