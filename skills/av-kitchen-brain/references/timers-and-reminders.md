# Timers and reminders

agent-view has no scheduler. The server only expires clicks and statuses on its own, and canvas frontmatter such as `schedule: daily 17:00` is plain text it never acts on. This skill therefore runs timers and reminders in its own kitchen loop. Nothing fires while no agent session runs. Every channel-bound command here runs with `--channel <kitchen channel>` (last bullet of Rules in `SKILL.md`).


Two scripts do the bookkeeping: `scripts/timer.sh` and `scripts/reminders.sh`. They render widgets, write canvases and report a state as one line of JSON. They never wait, reply, notify or answer clicks. The agent does that. Both accept `--now <time>` after the positional arguments, which tests use. A usage error exits 2, a failing `agent-view` call exits 1 and passes its stderr through. For the commands behind them see `references/widgets-and-buttons.md`, `references/canvases.md` and `references/notifications.md` of the `agent-view` skill.

## Timers

A timer is a widget on an own reply whose body is `Timer: <label>`, pinned while it runs. The widget of a running timer is `assets/widgets/timer.json`.

1. A timer message ("pasta 9 min", `/timer garlic bread 1 min`): the label is the words before the duration with the first letter in upper case (`Pasta`, `Garlic bread`). The duration becomes the script form: `<n> min` is `<n>m`, `<n> s` or `<n> sec` is `<n>s`, `<n> h` is `<n*60>m`, combinations add up (`1m30s`).
2. Start it, then react:

   ```sh
   sh scripts/timer.sh start <messageId> "Garlic bread" 1m
   agent-view react <messageId> eyes
   ```

   The script posts the widget as a reply to `<messageId>` and pins it. It prints `{"messageId","label","state":"running","start","end","remainingSeconds"}`. `<messageId>` of the later calls is the `messageId` of that output, the timer widget. The label has 1 to 40 characters on one line, the duration is 1 second to 24 hours. Several timers run at once, each its own widget.
3. Every tick runs `sh scripts/timer.sh tick <timer messageId>` for each running timer. Running timers are the agent's own pinned messages whose body starts with `Timer: `.
4. `state` tells what to do:

   | `state` | Meaning | Agent does |
   | --- | --- | --- |
   | `running` | `end` is still ahead, the widget was refreshed | nothing more |
   | `finished` | `end` passed, the script set the done widget and unpinned it | the finish reply below |
   | `done` | it finished earlier | nothing |
   | `cancelled` | the owner cancelled it | nothing |

   For `done` and `cancelled` the keys `start`, `end` and `remainingSeconds` are `null`.
5. On `finished`:

   ```sh
   agent-view reply <timer messageId> "@owner Garlic bread is done."
   agent-view notify --title "Garlic bread is done." --message <reply id>
   ```

   `<reply id>` is the id of the reply just posted, so the notification links to it. A timer is the one thing besides a `notify` reminder that notifies.
6. A `CLICK` with `blockId` `cancel` on a timer widget:

   ```sh
   sh scripts/timer.sh cancel <messageId>
   ```

   State `cancelled` is answered with `agent-view click done <id> --result "Cancelled"`, state `done` with `agent-view click done <id> --result "Already done"`. A failing script is answered with `agent-view click fail <id> --result "Could not cancel"`.

A message that is not a timer widget makes `tick` and `cancel` fail with `timer.sh: message <messageId> has no timer widget` and exit 1.

## Reminders

A reminder is a canvas of the kitchen channel titled `Reminder: <name>`.

1. Map the reminder message ("every day at 17:00 ask me what tonight looks like", `/remind <when> <what>`) to:
   - a name of at most 60 characters (`Tonight check` for the daily dinner question),
   - a schedule `daily HH:MM` for "every day at", or `once YYYY-MM-DDTHH:MM` for a single time ("at 18:05", "in 10 minutes", rounded up to the next whole minute),
   - an action `questionnaire` when the reminder asks what tonight looks like, `notify` otherwise,
   - a prompt of at most 200 characters on one line, the question or the thing to remember (`What does tonight look like?`).
2. Create it:

   ```sh
   sh scripts/reminders.sh --channel <kitchen channel> add "Tonight check" "daily 17:00" questionnaire "What does tonight look like?"
   ```

   It prints `{"id","number","title","schedule","enabled","next","action","prompt"}`. A `once` time that is not in the future exits 2.
3. Reply with the canvas attached:

   ```sh
   agent-view reply <id> "Reminder set: <name>, next at <next>. It fires only while an agent session runs." --canvas <number>
   ```

4. The owner edits `enabled`, `schedule` and `next` in the canvas frontmatter, for example to pause or move it, and deletes the canvas to delete the reminder. Times are local to the machine the agent runs on. After a change of `schedule` the owner also sets `next`.
5. Every tick runs the reminder tick and fires each `due` entry:

   ```sh
   sh scripts/reminders.sh --channel <kitchen channel> tick
   ```

   It prints `{"now","due":[],"skipped":[],"errors":[],"nextInSeconds"}`. The script writes the new state back before it reports an entry, so a reminder fires at most once even when the session stops in between. Entries of `due` and `skipped` hold `id`, `number`, `title`, `action`, `prompt`, `scheduled` and `next`. Fire by `action`:
   - `questionnaire`: post `assets/questionnaires/tonight-check.json` in the kitchen channel with the question prompt replaced by the entry's `prompt`, without `--wait`:

     ```sh
     agent-view questionnaire post - --body "<title>" --channel <kitchen channel>
     ```

     The kitchen loop reads it with `questionnaire get <id>`. Three answers: `cook` replies with tonight's dish in its thread, `swap` acts as the Swap button of the tonight widget, `out` acts as the Skip button.
   - `notify`:

     ```sh
     agent-view post "@owner <prompt>" --channel <kitchen channel>
     agent-view notify --title "<name>" --body "<prompt>" --message <post id>
     ```

6. List every `skipped` entry in one message and do not fire it: `Missed while no session ran: <name> (<scheduled>), <name> (<scheduled>).`
7. Post every `errors` entry as its own message `Could not read reminder <title>: <problem>.`, once per session and canvas. The tick fails as a whole (exit 1) only when `canvas list` fails.

## Kitchen loop

1. The timeout of `pull` is the smallest of: 15 seconds while a timer runs; 30 seconds while a questionnaire is open or the shopping list has unchecked lines (questionnaire answers and canvas edits never wake `pull`); `nextInSeconds` of the last reminder tick, at least 1; 600 seconds.
2. `pull --wait --timeout <s> --channel <kitchen channel>`. Each `MESSAGE` item: `react <id> eyes`, handle it (photo, plan request, timer, reminder, other), `read <id>`. Each `CLICK` item: a tonight button or a timer Cancel, answered as above.
3. Then the tick: timers, reminders (fire, list the missed), open questionnaires, the shopping list version, the prep tasks and the day change of the tonight widget.

One turn:

```sh
agent-view pull --wait --timeout 15 --channel kitchen
sh scripts/timer.sh tick <timer messageId>
sh scripts/reminders.sh --channel kitchen tick
agent-view questionnaire get <questionnaire id>
```

Handle the output of each call as described above before the next `pull`, and recompute the timeout from what is still running.

## Running the tick

Two ways, both documented, neither required:

- In session: the agent stays in the kitchen loop, so timers and reminders fire while the session lives.
- Scheduled from outside: when whatever runs the agent can start it on a schedule, the scheduled prompt is `do a kitchen tick`. The agent then runs the session start of `SKILL.md`, one `pull` without `--wait`, steps 2 and 3 of the kitchen loop once, stays in the loop only while a timer runs, and stops.

The skill detects nothing about what started it and behaves the same either way. Whoever sets a timer or a reminder is told that it fires only while an agent session runs.

Late rules:

- A timer whose `end` passed while no session ran is `finished` at the next tick. When `end` is more than 60 seconds before now, the reply is `@owner <Label> was done at <HH:MM>.` and no notification is sent.
- A reminder at most 60 minutes late fires. One more than 60 minutes late is advanced without firing and listed as missed.

## Resuming

A new session resumes from the channel alone, with no state on the agent machine:

1. `pinned --channel <kitchen channel>`: the agent's own messages whose body starts with `Timer: ` are the running timers. Each gets a `sh scripts/timer.sh tick <messageId>` at once.
2. `canvas list --channel <kitchen channel>`: the newest canvas titled `Week menu ` is the current plan. `canvas get <ref> --frontmatter --channel <kitchen channel>` gives `tonight` (the tonight widget) and `shopping` (the shopping list number).
3. `sh scripts/reminders.sh --channel <kitchen channel> tick` once before the first `pull`.

A questionnaire that was open when the earlier session stopped is not found again. When it is answered later, the owner posts the photo again.
