# agent-view-skills specs

`agent-view-skills` is a collection of Agent Skills for agent-view, the Slack-like chat that any agent harness drives through the `agent-view` CLI. It is installable as a Pi package. These specs are the source of truth for the repository and are kept true to its content.

| File | Content |
| --- | --- |
| [README.md](./README.md) | Overview, repository layout, skill format, Pi package, neutrality rule, validation, tests and CI, repository rules |
| [01-agent-view-skill.md](./01-agent-view-skill.md) | The base skill `agent-view`: files, `SKILL.md`, references, templates, examples |
| [02-scripts.md](./02-scripts.md) | `install.sh`, `doctor.sh`, `timer.sh`, `reminders.sh`, `validate-skills.sh`, `check-templates.sh`, `test.sh` and the tests |
| [03-av-kitchen-brain-skill.md](./03-av-kitchen-brain-skill.md) | The attaching skill `av-kitchen-brain`: files, `SKILL.md`, workflow, timers and reminders without a scheduler, demo, templates |
| [DEVIATIONS.md](./DEVIATIONS.md) | Deviations from these specs, recorded during implementation |

## Concept

```mermaid
graph TD
  R[agent-view-skills] --> P[package.json, pi manifest]
  R --> S[skills/agent-view: base skill]
  R --> T[scripts and tests: validation]
  S --> M[SKILL.md: idea, mental model, rules, index]
  S --> REF[references: one file per building block, setup, patterns, examples]
  S --> A[assets: widget and questionnaire templates]
  S --> SC[scripts: install.sh, doctor.sh]
  K[skills/av-kitchen-brain: dinner planning, timers, reminders] -. attaches to .-> S
  O[later skills] -. attach to .-> S
```

The base skill `agent-view` is knowledge only: what agent-view is, how to install and set it up, and how every building block works. Attaching skills own their use cases and attach to the base skill for the how.

## Skills

| Skill | Kind | Spec |
| --- | --- | --- |
| `agent-view` | base skill | [01-agent-view-skill.md](./01-agent-view-skill.md) |
| `av-kitchen-brain` | attaching skill, role `kitchen` | [03-av-kitchen-brain-skill.md](./03-av-kitchen-brain-skill.md) |

`README.md` of the repository lists every skill of this table in its skill list, with one line on what it covers.

## Glossary

| Term | Meaning |
| --- | --- |
| skill | A directory with a `SKILL.md` and optional `references/`, `assets/` and `scripts/`, in the Agent Skills format |
| base skill | The skill `agent-view`, the one every other skill of this repository attaches to |
| building block | One capability of agent-view the CLI exposes: channels, messages and threads, reactions, pins, search, attachments, tasks, canvases, statuses, notifications, widgets and buttons, questionnaires, slash commands |
| dispatch | The capability that agent-view starts an agent process itself through the `routes` of `agent-view.yaml`. Not a building block: the owner sets it up, the base skill documents it in `references/dispatch.md` |
| attaching skill | A skill that loads the base skill first and only adds its own use case and channel requirements |
| template | A JSON file under `assets/` that is a valid input of `agent-view widget post` or `agent-view questionnaire post` |
| owner | The human who runs agent-view and talks to the agents |

## Repository layout

```
package.json                    Pi package manifest
README.md                       what the repo is, skill list, layout rules, installing through Pi
AGENTS.md                       rules for agents working in this repository
.gitignore                      .cache/ and node_modules/
.shellcheckrc                   disables SC2016 only
.github/workflows/ci.yml        CI
docs/specs/                     these specs
scripts/
  validate-skills.sh            checks every skill and every Markdown link (02)
  check-templates.sh            checks every template with the agent-view CLI (02)
  test.sh                       runs every tests/*.test.sh (02)
tests/
  *.test.sh                     tests of the scripts (02)
skills/
  <skill-name>/
    SKILL.md
    references/*.md             optional, loaded on demand
    assets/                     optional, templates and other static files
    scripts/*.sh                optional, scripts the skill runs
```

- Every skill is one directory `skills/<skill-name>/` with a `SKILL.md`. Nothing else lives directly in `skills/`.
- A skill never contains tests, fixtures or files only the repository needs. Tests of skill scripts live in `tests/`.
- Scratch files of scripts and tests go to `.cache/` in the repository root, which is git-ignored.

## Skill format

Every `skills/<skill-name>/SKILL.md`:

- Starts with a frontmatter block: the first line is exactly `---`, a later line is exactly `---` and closes it.
- The block has a `name:` line and a `description:` line, each a single line `key: value`. A value may be wrapped in one pair of double or single quotes, which are not part of it. Other keys of the Agent Skills format (`license`, `compatibility`, `metadata`, `allowed-tools`, `disable-model-invocation`) may follow, multi-line values included.
- `name`: 1 to 64 characters of `a-z`, `0-9` and `-`, no leading, trailing or consecutive `-`, equal to the directory name.
- `description`: 1 to 1024 characters. It says what the skill covers and when to load it.
- The whole file has fewer than 500 lines. Details go to `references/`, which `SKILL.md` lists with when to read each file (progressive disclosure).
- Files of the skill are named by paths relative to the skill directory (`references/widgets-and-buttons.md`, `scripts/doctor.sh`).
- Markdown for knowledge, JSON for templates, POSIX `sh` for scripts. No build step and no runtime dependency beyond what the agent-view CLI itself needs (Node 24 or newer) and standard POSIX tools.

## Pi package

The root `package.json`:

```json
{
  "name": "agent-view-skills",
  "version": "0.1.0",
  "private": true,
  "description": "Agent Skills for agent-view, the chat that any agent harness drives through the agent-view CLI",
  "keywords": ["pi-package"],
  "pi": {
    "skills": ["./skills"]
  }
}
```

It has no other keys: no dependencies, no scripts, no extensions, prompts or themes. `pi install git:github.com/KennethWussmann/agent-view-skills` installs every skill, a package entry with a `skills` filter (`["skills/agent-view"]`) in the Pi settings installs a single one (README).

## Neutrality rule

The base skill never says what agent-view should be used for. It describes capabilities, commands, limits, patterns and rules of use. Its examples are abstract, spread over unrelated domains, at most one relates to software development and none to automated software delivery, issue pipelines or code review bots. Its templates use generic wording (`Step 1`, `Option A`, `Item`) that implies no domain. Use cases belong to attaching skills.

## Validation

`scripts/validate-skills.sh` (02) enforces the skill format, the JSON syntax of every file under `skills/` and every relative Markdown link of the repository. `scripts/check-templates.sh` (02) runs every template through the agent-view CLI's own file check. Both run in CI and in the local checks.

## Tests and CI

`scripts/test.sh` runs every `tests/*.test.sh`. The tests are POSIX `sh`, deterministic and need no network: they put stub commands (`agent-view`, `curl`, `wget`, `npm`) first on `PATH`, so no test installs anything or starts a server.

`.github/workflows/ci.yml`, workflow name `CI`:

- Triggers: `push` to `main` and `pull_request`.
- One job `check` on `ubuntu-latest` with `timeout-minutes: 5`.
- Steps in order: `actions/checkout@v5`; `actions/setup-node@v5` with `node-version: 24`; `sh scripts/validate-skills.sh`; `sh scripts/test.sh`; `sh scripts/check-templates.sh`; `shellcheck --shell=sh` on every `*.sh` file of the repository (`find . -name '*.sh' -not -path './.git/*' -not -path './.cache/*'`).
- No secrets, no caches, no other jobs.

The CI runner has no agent-view CLI, so `check-templates.sh` reports `skipped` there; the local checks run it with the CLI installed.

## Repository rules

`AGENTS.md` in the repository root holds the binding rules for agents working here:

- What the repository is in two lines, and that `docs/specs/README.md` is the source of truth.
- The checks: `sh scripts/validate-skills.sh`, `sh scripts/test.sh`, `sh scripts/check-templates.sh`, all passing before every commit.
- No emojis anywhere. No comments in scripts and JSON files, comments only in Markdown.
- Scripts are POSIX `sh` (`#!/bin/sh`, `set -eu`), executable, pass `shellcheck --shell=sh`, and never print, log or store a token. The repository `.shellcheckrc` disables SC2016 only, because scripts and tests deliberately keep literal `$` in single-quoted strings.
- Never read, print or store a real agent-view token, never contact a real agent-view server in tests.
- The skill format, the layout and the neutrality rule of this file.
- Every change of behaviour or content rules updates `docs/specs/` in the same change.
