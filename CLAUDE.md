# Claude notes for this fork

This checkout is matthewdyso/tether, a fork of viktor-svirsky/tether.

- Read FORK.md first. It has the fork-only features, past decisions, what was tested and what's next. Update it before a session ends.
- Remotes: `fork` is the user's repo, and `origin` is upstream. Push only to `fork` unless the user asks for an upstream PR.
- After a change, run `swift test`, then the deep-review skill against the base branch.
- Write detailed commit bodies: what changed, why, what was decided, and how it was tested (unit tests, UI tests, on the iPhone or not yet). The SessionStart hook shows the fork's commits with their bodies to every new or compacted session, so the history carries the context.
- Hooks (`.claude/settings.json`, scripts in `scripts/claude/`):
  - On start, resume and compaction: FORK.md and the fork's commits since the upstream release branch go into context.
  - On stop: when commits are newer than FORK.md, Claude is asked once to update FORK.md and commit it.
