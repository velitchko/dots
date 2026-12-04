---
# SPDX-License-Identifier: GPL-3.0-or-later
description: Review the current diff (or a ref range) for bugs
argument-hint: "[ref-range or focus]"
---
Review ${1:-the uncommitted changes (`git diff HEAD`)} like a careful senior reviewer.
Read the surrounding code, not just the hunks. Report only real problems:
correctness bugs, broken edge cases, security issues, violated repo rules
(AGENTS.md / CLAUDE.md). For each: file:line, what breaks and a concrete
scenario, and a suggested fix. Rank most severe first. Don't edit files.
