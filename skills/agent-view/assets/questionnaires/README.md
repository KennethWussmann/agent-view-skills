# Questionnaire templates

Templates for `agent-view questionnaire post`. Copy one, change the wording and post it. The file format is described in `references/questionnaires.md`.

| File | Demonstrates | Post with |
| --- | --- | --- |
| `single-choice.json` | the one-click shape: one `single` question with three options, one recommended | `agent-view questionnaire post assets/questionnaires/single-choice.json --reply <id> --wait` |
| `multi-step-form.json` | a pane form with `single`, `multi`, `text`, `number`, `boolean` and `date` questions and branching with `when` and `whenMatch` | `agent-view questionnaire post assets/questionnaires/multi-step-form.json --reply <id> --wait` |
| `rank.json` | ordering four options with a `rank` question | `agent-view questionnaire post assets/questionnaires/rank.json --reply <id> --wait` |
| `confirm-button.json` | an inline confirmation with a `primary` and a `destructive` button | `agent-view questionnaire post assets/questionnaires/confirm-button.json --reply <id> --wait` |
| `visual-choice.json` | a one-click choice with a `visual` on the question and on each option, HTML with inline CSS only | `agent-view questionnaire post assets/questionnaires/visual-choice.json --reply <id> --wait` |
