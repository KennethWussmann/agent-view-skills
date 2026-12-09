# Widget templates

Templates for `agent-view widget post` and `agent-view widget set`. Copy a file, change the values and post it. Replace `<id>` with a message id. See `references/widgets-and-buttons.md` for every block type and limit.

| File | Demonstrates | Post with |
| --- | --- | --- |
| `progress.json` | a running job with a percentage | `agent-view widget post assets/widgets/progress.json --reply <id>` |
| `status-buttons.json` | a status with actions | `agent-view widget post assets/widgets/status-buttons.json --reply <id>` |
| `checklist.json` | a list of steps and their state | `agent-view widget post assets/widgets/checklist.json --reply <id>` |
| `countdown.json` | a timer counting down | `agent-view widget post assets/widgets/countdown.json --reply <id>` |
| `stats.json` | key value figures | `agent-view widget post assets/widgets/stats.json --reply <id>` |
