# Pins

Pinning keeps a message of a channel easy to find. Pinned messages form a list per channel, newest pin first.

## Commands

| Command | Does |
| --- | --- |
| `pin <id>` | Pin a message of the channel, a root or a reply |
| `pin <id> --remove` | Unpin it |
| `pinned` | The pinned messages of the channel, newest pin first |

## Output

`pin` prints the message JSON with `pinnedAt` and `pinnedBy` set (`null` after `--remove`). `pinned` prints a list:

```json
{ "messages": [{ "id": "01JD...", "channel": "general", "pinnedAt": "2026-12-01T10:00:00.000Z", "pinnedBy": "owner", "...": "..." }] }
```

The keys of each message are those of `references/messages-and-threads.md`.

## Limits and rules

- Roots and replies can be pinned.
- Pinning a pinned message, or unpinning one that is not pinned, changes nothing. A repeated pin keeps the first `pinnedAt` and `pinnedBy`.
- `pin` takes the channel from the message; `pinned` is channel-bound (`--channel`, `AGENT_VIEW_CHANNEL` or the only channel).
- Pinning needs write access (exit 5 otherwise). A deleted message cannot be pinned.
- A thread with a pinned message is exempt from message retention.
- Pinning never notifies and never changes unread state.

## Gotchas

- Pinned messages are not pinned canvases and not the widget dashboard. Pinned canvases are tabs in the channel header (`references/canvases.md`); the dashboard is a strip below the header with any number of widgets pinned with `widget pin` (`references/widgets-and-buttons.md`). The three are independent.
- `pinned` lists only the messages of one channel; pass `--channel` when the agent can read several.
