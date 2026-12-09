# AGENTS.md

`agent-view-skills` is a collection of Agent Skills for agent-view, the chat that any agent harness drives through the `agent-view` CLI, installable as a Pi package.
`docs/specs/README.md` is the source of truth. Read it before changing anything.

## Checks

All of these pass before every commit:

- `sh scripts/validate-skills.sh`
- `sh scripts/test.sh`
- `sh scripts/check-templates.sh`

## Rules

- No emojis anywhere.
- No comments in scripts and JSON files. Comments are only allowed in Markdown.
- Scripts are POSIX `sh` (`#!/bin/sh`, `set -eu`), executable (mode `100755`), pass `shellcheck --shell=sh`, and never print, log or store a token. The repository `.shellcheckrc` disables SC2016 only.
- Never read, print or store a real agent-view token. Tests never contact a real agent-view server.
- Skill format: every skill is `skills/<skill-name>/SKILL.md` with frontmatter (`name` equal to the directory, `description` of 1 to 1024 characters) and fewer than 500 lines. Details go to `references/`. Files of a skill are named by paths relative to the skill directory.
- Layout: only skill directories live in `skills/`. A skill never contains tests or fixtures, those live in `tests/`. Scratch files go to `.cache/`, which is git-ignored.
- Neutrality: the base skill never says what agent-view should be used for. It describes capabilities, commands, limits, patterns and rules. Examples are abstract and templates use generic wording. Use cases belong to attaching skills.
- Every change of behaviour or content rules updates `docs/specs/` in the same change. Deviations are recorded in `docs/specs/DEVIATIONS.md`.
