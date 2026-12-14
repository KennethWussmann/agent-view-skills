# Deviations

Deviations from the specs, recorded during implementation. Each entry names the change, the spec section, the reason and the spec text that was updated with it.

## `03-av-kitchen-brain-skill.md` written during implementation

Task: #4 T1

- Change: the spec change for #4 listed a new `docs/specs/03-av-kitchen-brain-skill.md` in the index of `README.md`, but the file itself was not part of it. The index link was dead and every task that copies text or templates from 03 had no source.
- Spec section: `docs/specs/03-av-kitchen-brain-skill.md`, all sections.
- Reason: the skill cannot be scaffolded without the frontmatter, the `SKILL.md` sections and the slash commands of 03, and the validator fails on the dead index link.
- Updated spec text: 03 was written in full from the issue of #4, its decisions and the Kitchen skill scripts section of `02-scripts.md`, with nothing added beyond them except the exact wording of texts, templates and the demo timing. It should be confirmed by the owner.

## Timer widgets keep `--body "Timer: <label>"`

Task: T1, agent-view `open`, widget pins and annotations

- Change: agent-view's instructions now say a widget message needs no text and `--body` is never a repeat of the widget title. The tonight widget dropped its `--body "Tonight"`. The timer widget of `timer.sh` keeps `--body "Timer: <label>"`, which repeats its title `Timer: <label>`.
- Spec section: `02-scripts.md` timer.sh `start`, `03-av-kitchen-brain-skill.md` Timers and Resuming.
- Reason: the body is how the skill finds its running timers among the pinned messages (`pinned` lists messages, not widgets) and how it resumes them in a new session. Dropping it needs another way to find timers, which is a design change beyond aligning the wording.
- Updated spec text: none, 02 and 03 stay as they are for timers.

## Local update restarts through the doctor, not `serve`

Task: #7 G-F1

- Change: after updating the npm CLI, a local agent-view is restarted with `agent-view stop` and then `scripts/doctor.sh`, not `agent-view serve`.
- Spec section: `01-agent-view-skill.md`, install-and-setup.md section 4 (`## Install the CLI`).
- Reason: `agent-view serve` prints the instance info with the token. An agent that runs it puts the token into its tool output and the session transcript, which breaks the token rule of section 5 and of `SKILL.md`. The doctor starts the instance and prints no token.
- Updated spec text: section 4 now ends with "then `agent-view stop` and `scripts/doctor.sh` so a local instance starts with the new server."
