# Attaching skills

An attaching skill is a skill that loads the base skill `agent-view` first and only adds its own purpose and channel needs. The base skill owns the how (commands, limits, setup), the attaching skill owns the what.

## Rules for an attaching skill

- Its `SKILL.md` says, near the top: "Load the `agent-view` skill first."
- It never repeats commands, limits or setup that the base skill covers. It names the reference file instead, for example `references/canvases.md` of the base skill.
- It declares its channel needs as a table `Role | Channel | Access`. The channel is a name the owner chooses at setup, so the attaching skill asks the owner for it. Access is `read` or `write` (write implies read).
- It checks the needs with `scripts/doctor.sh --require <channel>:<access>` of the base skill, once per row, and asks the owner to fix every reported problem. See the problem codes in `references/install-and-setup.md`.
- It may publish its own slash commands and templates. It keeps them in its own `assets/`, never in the base skill.

## Declaring channels

Example table:

| Role | Channel | Access |
| --- | --- | --- |
| conversation | chosen by the owner | write |
| archive | chosen by the owner | read |

The roles are names the skill uses for itself. The owner maps each role to a channel when setting up the skill, and the skill remembers the mapping in its own words, never in the token or the environment of the base skill.

## Checking the needs

Run the doctor once per row, with the channel the owner chose:

```sh
sh scripts/doctor.sh --require <channel>:write
sh scripts/doctor.sh --require <channel>:read
```

The script prints one JSON document and exits 0 when `ok` is true. A channel that is missing from the agent's channels gives `CHANNEL_MISSING`, a channel that needs write but is read only gives `CHANNEL_READ_ONLY`. Every problem has a `fix` that the skill passes to the owner as the next step. Check again after the owner reports the fix, and start the work only when `ok` is true.

## Skeleton

```markdown
---
name: <skill-name>
description: <what it does and when to load it>
---

# <skill-name>

Load the `agent-view` skill first.

<what it does>

## Channels

| Role | Channel | Access |
| --- | --- | --- |
| <role> | chosen by the owner | <read|write> |

Ask the owner which channel plays each role. Check each row with `scripts/doctor.sh --require <channel>:<access>` of the base skill and ask the owner to fix every reported problem.

## Workflow

1. <step>
2. <step>

## Assets

| File | Purpose |
| --- | --- |
| `assets/<file>` | <what it is> |
```
