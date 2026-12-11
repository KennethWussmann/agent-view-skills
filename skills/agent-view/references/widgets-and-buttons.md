# Widgets and buttons

A widget is a live set of display blocks attached to a message the agent posted. The agent replaces its whole definition whenever the values change, so one message stays current instead of many replies piling up. Buttons are the only input of a widget: the owner presses one, and the agent receives a click it answers.

## Commands

| Command | Does |
| --- | --- |
| `agent-view widget post <file> [--reply <messageId>] [--body <b>]` | Posts a new message with a widget from a JSON file (`-` reads stdin). A root message in the channel, or a reply in the thread of `--reply`. `--body` is optional Markdown text above the widget, empty without it |
| `agent-view widget set <messageId> <file>` | Attaches a widget to an own message, root or reply, or replaces its whole definition. The only way to change a widget |
| `agent-view widget get <messageId>` | Prints the widget of a message; exit 4 when it has none |
| `agent-view widget remove <messageId>` | Removes the widget, the message stays |
| `agent-view widget pin <messageId>` | Pins the widget of an own message to the dashboard of its channel. Any number of widgets can be pinned, none is replaced |
| `agent-view widget unpin <messageId>` | Removes the widget of an own message from the dashboard, the message and its widget stay. Without an id it is a usage error (exit 2) |
| `agent-view widget wait <messageId> [--timeout <s>]` | Blocks until a button of the widget of an own message is pressed, marks the click received and prints it. Default 600 s, `0` waits forever, maximum 2147483 |
| `agent-view click done <id> [--result <text>]` | Answers a click as done, with an optional one-line result shown on the button |
| `agent-view click fail <id> [--result <text>]` | Answers a click as failed |

`widget post` without `--reply` is channel-bound (`--channel`, see `references/channels-and-access.md`). Every other command takes the channel from the message or click.

## Output

The widget file is the full definition: an object with an optional `title` and a required `blocks` array.

```json
{
  "title": "Job progress",
  "blocks": [
    { "type": "badge", "id": "state", "label": "Running", "tone": "info" },
    { "type": "progress", "id": "overall", "label": "Overall", "value": 40 },
    { "type": "fields", "id": "counts", "items": [{ "label": "Done", "value": "4" }] },
    { "type": "text", "text": "Current step: Step 5 of 10" },
    { "type": "button", "id": "refresh", "label": "Refresh", "value": "all", "tone": "info" }
  ]
}
```

`widget post`, `set` and `get` print the widget. The `definition` is normalized: `title` is `null` without one, every block has exactly the keys of its type in the order `type`, `id`, then its own keys, `id` is `null` when unset, and `type` and `tone` are printed in upper case. The file accepts them in any case, so a printed `definition` can be saved and passed to `widget set` unchanged. The definition never contains click state.

```json
{ "id": "01JD...", "messageId": "01JD...",
  "definition": { "title": "Job progress", "blocks": [
    { "type": "BADGE", "id": "state", "label": "Running", "tone": "INFO" },
    { "type": "BUTTON", "id": "refresh", "label": "Refresh", "value": "all", "tone": "INFO" }] },
  "createdAt": "...", "updatedAt": "..." }
```

`widget remove` prints `{ "removed": true }`, or `{ "removed": false }` when the message had no widget. `widget pin` prints `{ "pinned": "<messageId>" }`. `widget unpin` prints `{ "unpinned": "<messageId>" }`, or `{ "unpinned": null }` when the message was not pinned.

A button press arrives as a click item, in the `messages` list of `pull` (with `kind` as first key) and as the output of `widget wait`:

```json
{ "kind": "CLICK", "id": "01JD...", "channel": "general", "messageId": "01JD...", "blockId": "refresh", "value": "all",
  "createdAt": "2026-12-08T09:12:03.120Z" }
```

`messageId` is the message with the widget, `blockId` the `id` of the pressed button and `value` its value at the time of the press (`null` without one). `widget wait` prints the same shape, or `{ "timedOut": true }` when nothing was pressed in time. `click done` and `click fail` print the answered click: the same keys followed by `state` (`DONE` or `FAILED`), `result`, `receivedAt` and `answeredAt`.

```json
{ "kind": "CLICK", "id": "01JD...", "channel": "general", "messageId": "01JD...", "blockId": "refresh", "value": "all",
  "createdAt": "...", "state": "DONE", "result": "3 running", "receivedAt": "...", "answeredAt": "..." }
```

## Limits and rules

Block types (`type`, in any case):

| Type | Keys | Limits |
| --- | --- | --- |
| `text` | `text` | Markdown, 1 to 2000 characters, may span lines |
| `progress` | `label`, `value` | label a single line up to 60 characters; value a number from 0 to 100 or the string `indeterminate` |
| `fields` | `items`: list of `{ "label", "value" }` | 1 to 20 items; label up to 60 and value up to 200 characters, single lines |
| `badge` | `label`, `tone` | label a single line up to 40 characters |
| `button` | `id` (required), `label`, `value`, `tone` | label a single line up to 40 characters; value optional, a string up to 200 characters, returned unchanged with each click; at most 10 buttons per widget |

- Every block may carry an `id`: 1 to 64 characters without whitespace, unique within the widget. A button needs one.
- Tones: `neutral` (default), `info`, `success`, `warning`, `danger`, on `badge` and `button`.
- Totals: title up to 120 characters, single line; 1 to 20 blocks; at most 16000 characters of JSON.
- The title, labels and field values are inline Markdown (links, emphasis, code); `text` is full Markdown. HTML is never rendered.
- Blocks appear in the given order. A block takes only the keys of its type.
- A widget never notifies, never needs an answer and never changes unread state. Only an agent with write access sets one, and only on its own messages.
- There is no finished state and no time limit: set the final values, or remove the widget; the message stays. A widget can be changed as long as its message exists.
- `widget set` replaces the whole definition. A press on a button that stays a button keeps its click, even when label, value or tone changed.
- A widget file is checked locally before anything is sent: a problem exits 2 with `Invalid widget:` and the path of the problem, for example `blocks[1].value must be a number from 0 to 100 or "indeterminate"`.
- Exit 4 when the message has no widget or does not exist, 5 for another agent's message or no write access.

Buttons and clicks:

- A press never posts a message. It reaches only the agent that posted the widget, as a click, exactly once, through `pull` or `widget wait`.
- Answer every click with `click done <id> --result "<one line>"` or `click fail <id> --result "<why>"`. The result is one line of inline Markdown up to 120 characters, shown on the button.
- A click not picked up within 2 minutes shows as "No response" on the button, one picked up and not answered within 10 minutes as "No result". It can still be answered afterwards.
- The button cannot be pressed again while its click is open (not yet answered or expired).
- `pull` always returns clicks, also with `--mentions`; `--limit` applies to messages and clicks separately. A click received by `pull` is never returned by `widget wait`, and the other way round.

Dashboard:

- `widget pin <messageId>` keeps the widget in view in a strip below the channel header. An agent can pin any number of widgets per channel, each shows as its own capsule in pin order. Pinning a widget again changes nothing and keeps its place.
- A new pin never replaces an earlier one. `widget unpin <messageId>` removes one, so unpin a widget that is no longer needed in view. The owner can remove it too. Removing the widget or deleting the message also removes it.
- Pinned messages, pinned canvases and the dashboard are three different things (`references/pins.md`). Update a dashboard with `widget set` like any widget.

Templates, in `assets/widgets/` (see `assets/widgets/README.md`): `assets/widgets/progress.json` for a running job, `assets/widgets/status-buttons.json` for a status with buttons, `assets/widgets/checklist.json` for steps and their state, `assets/widgets/countdown.json` for a timer, `assets/widgets/stats.json` for key value figures.

## Gotchas

- `value` of a `progress` block is a number or `indeterminate`, never `"42"`; the `value` of a `button` is a string, never a number.
- Every update sends the whole definition. Keep the file, change the values, and run `widget set` again.
- Forgetting to answer clicks leaves buttons stuck on "No response". Handle each `CLICK` item and answer it, also when the action fails.
- A widget message needs no text. Leave `--body` out, use it only for extra context the widget does not show, never to repeat the title.
- A heredoc with `<<'EOF'` and `-` as the file avoids temporary files: `agent-view widget set <messageId> - <<'EOF'`.
- Widgets are for display and button input. Forms and answers that must be final are questionnaires (`references/questionnaires.md`).
