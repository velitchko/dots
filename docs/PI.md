<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Pi coding agent

[pi](https://pi.dev) is a minimal terminal coding agent that leaves most features
to extensions. `./install.sh --with-pi` installs it and the extensions/skills
that make it work like Claude Code or Codex, against local models (Ollama) or
any provider you log in to.

```sh
~/Scripts/intelligence.sh setup     # once: Ollama + 32K context (sudo); pi needs the context
./install.sh --skip-packages --with-pi
pi                                  # /model → ollama/<model> or a provider after /login
```

## What gets installed

| Piece | From | Claude Code equivalent |
| --- | --- | --- |
| `pi` 1.8.0 | npm, into `~/.local` (`PI_VERSION` in `installer/packages.sh`) | |
| MCP | built into pi (`pi mcp add …`, `/mcp`) | MCP servers |
| `pi-web-access` | `pi/packages.txt` | WebSearch / WebFetch |
| `pi-subagents` | `pi/packages.txt` | Task (subagents) |
| `superpowers` | `pi/packages.txt` | the same skills as in Claude Code |
| plan mode, todo, questionnaire | `pi/kessel/extensions/vendor/` (MIT, from pi's examples) | `/plan`, TodoWrite, AskUserQuestion |
| permission gate, protected paths | same | permission prompts for `rm -rf`/`sudo`, no writes to `.env`/`.git/` |
| git checkpoint | same | `/rewind` (restore code when forking from an earlier turn) |
| `ollama.ts` | `pi/kessel/extensions/` | — : every pulled Ollama model that supports tools appears as `ollama/<name>` |
| `notify.ts` | same | "done" notification (island), interactive sessions only |
| `/commit`, `/review`, `/init` | `pi/kessel/prompts/` | the same commands |

`pi/kessel` is registered by path, so edits in the repo apply after `/reload`.
Global instructions, if you want them: `~/.pi/agent/AGENTS.md` (pi also reads
`AGENTS.md`/`CLAUDE.md` in projects). Skills in `~/.agents/skills/` are picked up too.

## Local models

- Ollama serves 4096 tokens of context unless told otherwise; the system prompt
  and tools alone nearly fill that. `intelligence.sh setup` adds a systemd
  drop-in with `OLLAMA_CONTEXT_LENGTH=32768`; `intelligence.sh status` checks it.
- Small models (≈3B) often write tool calls as plain text instead of calling the
  tool; agentic coding wants a tool-trained model of 7B+ (e.g. a Qwen coder),
  ideally on a GPU. Models without tool support are left out of `/model`.

## Updating

Bump `PI_VERSION` / the pins in `pi/packages.txt`, re-run `--with-pi`, then
`pi update --extensions`. The vendored examples are refreshed by copying the same
files from the new pi release (`examples/extensions/`).

## Keys

Provider keys live in `~/.pi/agent/auth.json` (`/login`) or in environment
variables referenced from `models.json` (`"apiKey": "$NAME"`). Neither file is
part of the dots.
