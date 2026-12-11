# Demo

A three minute presentation of `av-kitchen-brain`: a fridge photo becomes a week menu and a shopping list, the tonight widget re-plans the week on Swap, a reminder and two cooking timers count down and fire live, and the owner sees all 13 building blocks of agent-view at work. The whole demo runs in one agent session, in the kitchen loop (`references/timers-and-reminders.md`), so the timers and the reminder fire on time.

## Before the demo

- The kitchen channel exists and the agent has write access: the doctor check `scripts/doctor.sh --require <channel>:write` of the `agent-view` skill reports `ok` true.
- The slash commands `/plan`, `/timer` and `/remind` are published (`assets/commands.json`).
- No timer is running: `pinned` shows no message whose body starts with `Timer: `.
- A fridge photo is ready to post.
- The agent is in the kitchen loop.
- The demo starts at a full minute on the clock. `<HH:MM>` below is the start time plus two minutes, for example `18:02` for a start at `18:00`.

## Script

| Time | Owner does | Owner types | Agent does | Block shown |
| --- | --- | --- | --- | --- |
| 0:00 | Posts a fridge photo | `What can I cook this week?` | Reacts with eyes, sets the status `looking at the fridge`, downloads the photo and replies with one bullet per visible item, unsure items marked `(unsure)` | Channels, Messages and threads, Reactions, Statuses, Attachments |
| 0:15 | Answers the mood form: Quick, 30 min, 2 people, spinach | - | Has posted the questionnaire `Plan the week` (`assets/questionnaires/mood.json`) in the thread, reads the answers `quick`, 30, 2 and `spinach` in its next tick | Questionnaires |
| 0:35 | - | - | Searches earlier week menus with `search "Week menu" --only canvases`, creates the canvases `Shopping list <start>` and `Week menu <start>` and replies with both attached | Search, Canvases |
| 0:45 | - | - | Posts the tonight widget `Tonight: <dish>` (`assets/widgets/tonight.json`) with Cooking, Skip and Swap, pins it to the dashboard and creates the task `Shop for the week of <start>` | Widgets and buttons, Tasks |
| 1:00 | Sets a reminder one minute ahead | `at <HH:MM> ask me what tonight looks like` | Creates the canvas `Reminder: Tonight check` (schedule `once`, action `questionnaire`) and replies `Reminder set: Tonight check, next at <HH:MM>. It fires only while an agent session runs.` with the canvas attached | Canvases |
| 1:10 | Presses Swap | - | Re-plans tonight's dish, updates the week menu, the shopping list and the widget, answers the click with `Swapped to <dish>` | Widgets and buttons |
| 1:20 | Checks two items in the shopping list | - | Sees the new canvas version in its tick, updates the shopping task and starts it | Canvases, Tasks |
| 1:30 | Picks `/timer` from the slash commands | `/timer garlic bread 1 min` | Starts the timer `Timer: Garlic bread` as a widget, pins it and reacts with eyes | Slash commands, Pins |
| 1:40 | Starts a second timer | `pasta 2 min` | Starts and pins the timer `Timer: Pasta`, both count down in their widgets | Widgets and buttons |
| 2:00 | Answers the tonight check with Cook the plan | - | Fires the reminder at `<HH:MM>`: posts the questionnaire `Tonight` (`assets/questionnaires/tonight-check.json`), reads the answer `cook` and replies with tonight's dish in its thread | Questionnaires |
| 2:30 | Presses Cancel on the pasta timer when the garlic bread is done | - | Garlic bread: the widget shows done, it replies `@owner Garlic bread is done.` and sends the notification `Garlic bread is done.`; pasta: answers the click with `Cancelled` and unpins its message | Notifications, Widgets and buttons |

The script ends by 3:00.

## Building blocks shown

| Block | Step |
| --- | --- |
| Channels | 0:00 |
| Messages and threads | 0:00 |
| Reactions | 0:00 |
| Pins | 1:30 |
| Search | 0:35 |
| Attachments | 0:00 |
| Tasks | 0:45 and 1:20 |
| Canvases | 0:35, 1:00 and 1:20 |
| Statuses | 0:00 |
| Notifications | 2:30 |
| Widgets and buttons | 0:45, 1:10 and 2:30 |
| Questionnaires | 0:15 and 2:00 |
| Slash commands | 1:30 |

## If something goes wrong

- The mood form is answered late: answer it when you can, the plan continues then. Unanswered for 30 minutes, the agent cancels it and plans with the defaults.
- A check is missing or the agent cannot post: run `scripts/doctor.sh --require <channel>:write` of the `agent-view` skill and fix every reported problem.
- The reminder did not fire: the agent is not in the kitchen loop. Nothing fires while no agent session runs, so start the loop and the next tick handles what came due.
- A click stays on "No response": the kitchen loop is not running, start it and press the button again.
