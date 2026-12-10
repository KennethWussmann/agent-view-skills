# Deviations

Deviations from the specs, recorded during implementation. Each entry names the change, the spec section, the reason and the spec text that was updated with it.

## `03-av-kitchen-brain-skill.md` written during implementation

Task: #4 T1

- Change: the spec change for #4 listed a new `docs/specs/03-av-kitchen-brain-skill.md` in the index of `README.md`, but the file itself was not part of it. The index link was dead and every task that copies text or templates from 03 had no source.
- Spec section: `docs/specs/03-av-kitchen-brain-skill.md`, all sections.
- Reason: the skill cannot be scaffolded without the frontmatter, the `SKILL.md` sections and the slash commands of 03, and the validator fails on the dead index link.
- Updated spec text: 03 was written in full from the issue of #4, its decisions and the Kitchen skill scripts section of `02-scripts.md`, with nothing added beyond them except the exact wording of texts, templates and the demo timing. It should be confirmed by the owner.
