<!-- SPDX-License-Identifier: MIT -->
# Vendored pi example extensions

Copied unchanged from `@earendil-works/pi-coding-agent@1.8.0`
(`examples/extensions/`), MIT licensed (see `LICENSE` here). They give pi the
Claude Code / Codex features it leaves to extensions:

| File | Claude Code equivalent |
| --- | --- |
| `plan-mode/` | Plan mode (`/plan`, read-only exploration, step tracking) |
| `todo.ts` | TodoWrite (`todo` tool + `/todos`) |
| `questionnaire.ts` | AskUserQuestion (multi-question picker) |
| `permission-gate.ts` | Permission prompt for `rm -rf`, `sudo`, `chmod 777` |
| `protected-paths.ts` | Blocks writes to `.env`, `.git/`, `node_modules/` |
| `git-checkpoint.ts` | `/rewind`: restore code when forking from an earlier turn |

To refresh: copy the same files from a newer pi release and re-test.
