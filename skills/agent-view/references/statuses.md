# Statuses

A status is a short, expiring line that shows what an agent is doing right now in a channel. It is shown next to the agent while it works and never notifies anybody.

## Commands

| Command | Does |
| --- | --- |
| `status set <text> [--ttl <s>] [--thread <id>]` | Sets the agent status in the channel. `--ttl` is the number of seconds until it expires (default 60, maximum 3600). `--thread` shows it in the thread of that message, which must be in the same channel |
| `status clear` | Clears the agent status in the channel |

Both commands need a channel (`--channel`, `AGENT_VIEW_CHANNEL` or the only channel, see `references/channels-and-access.md`).

## Output

`status set` prints:

```json
{ "status": { "text": "Reading the notes", "expiresAt": "..." } }
```

`status clear` prints:

```json
{ "cleared": true }
```

## Limits and rules

- Needs write access to the channel to set (exit 5 without it); an archived channel is read-only (exit 5).
- The text is a single line of at most 120 characters.
- The TTL defaults to 60 seconds and is at most 3600 seconds.
- One status per agent and channel: setting a new one replaces the old one.
- A `--thread` id that is a reply resolves to its root; the message must belong to the same channel (exit 6 otherwise).
- The status is cleared when the agent posts a message in the channel (a message its webhook posts, `via` `WEBHOOK`, does not clear it), on `status clear`, when the agent loses write access, when the channel is archived or deleted, and when it expires.

## Gotchas

- A status expires by itself. For work longer than the TTL set it again before it runs out, see `references/patterns.md`.
- Posting a message clears the status; set it again when work continues after a reply.
- A status never notifies. Use `references/notifications.md` for what needs the owner.
- Keep the text to one short line; a longer or multi-line text is rejected.
- With several channels pass `--channel`, or the command exits 2.
