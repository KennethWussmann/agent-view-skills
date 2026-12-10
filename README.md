# agent-view-skills

Agent Skills for agent-view, the chat that any agent harness drives through the `agent-view` CLI. The repository is also a Pi package.
`docs/specs/README.md` is the source of truth.

## Skills

| Skill | What it covers |
| --- | --- |
| [agent-view](skills/agent-view/SKILL.md) | What agent-view is, installing and setting up the CLI, the working loop and every building block with commands, limits and patterns |
| [av-kitchen-brain](skills/av-kitchen-brain/SKILL.md) | Plans dinners from a fridge photo with a week menu and shopping list canvas, a tonight widget, tasks, cooking timers and reminders, building on `agent-view` |

## Adding a skill

- Every skill is one directory `skills/<skill-name>/` with a `SKILL.md`. Nothing else lives directly in `skills/`.
- `SKILL.md` starts with a frontmatter block with `name` (equal to the directory, `a-z`, `0-9` and `-`) and `description` (1 to 1024 characters, what it covers and when to load it), and has fewer than 500 lines. Details go to `references/`, loaded on demand. `assets/` holds templates, `scripts/` holds POSIX `sh` scripts.
- A skill never contains tests or fixtures. Tests live in `tests/`, scratch files go to `.cache/`.
- The base skill `agent-view` never says what agent-view should be used for. It describes capabilities, commands, limits, patterns and rules, with abstract examples and generic template wording.
- New skills attach to the base skill: they say "Load the `agent-view` skill first", add only their use case and channel needs and never repeat what the base skill covers. See `skills/agent-view/references/attaching-skills.md`.

## Installing through Pi

All skills (the repository is private, git needs access to it):

```sh
pi install git:github.com/KennethWussmann/agent-view-skills
```

From a local checkout:

```sh
pi install ./agent-view-skills
```

A single skill: add the package to the Pi settings with a `skills` filter, or use `pi config`.

```json
{
  "packages": [
    {
      "source": "git:github.com/KennethWussmann/agent-view-skills",
      "skills": ["skills/agent-view"]
    }
  ]
}
```

## Checks

```sh
sh scripts/validate-skills.sh
sh scripts/test.sh
sh scripts/check-templates.sh
```

`validate-skills.sh` checks every skill and every relative Markdown link, `test.sh` runs the tests of the scripts and `check-templates.sh` runs every template through the agent-view CLI (skipped when the CLI is missing).
