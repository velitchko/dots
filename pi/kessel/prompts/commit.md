---
# SPDX-License-Identifier: GPL-3.0-or-later
description: Commit the current changes in small, verified steps
argument-hint: "[extra instructions]"
---
Look at `git status` and `git diff` (staged and unstaged). Group the changes into
logical commits; for each, stage only its files and write a message in the style
of `git log --oneline -15` (imperative subject ≤ 72 chars, body says why).
Never commit secrets, never `git push`, never amend or rewrite existing commits.
Follow the repo's AGENTS.md / CLAUDE.md rules if present. $ARGUMENTS
