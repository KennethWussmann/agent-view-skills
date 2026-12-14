# Notifications

A notification is a push message to the owner's devices. It reaches the owner even when they are not looking at the chat and even in muted channels, so it is the strongest way to get attention.

## Commands

| Command | Does |
| --- | --- |
| `notify --title <t> [--body <b>] [--message <id>]` | Sends a push notification to the owner. With `--message` it is linked to that message and its channel. Without `--message` it is linked to the selected channel when `--channel` or `AGENT_VIEW_CHANNEL` is set, and unlinked otherwise |

`notify` never picks the only channel on its own. The CLI has no priority or urgency flag; urgency is decided by whether you send one at all.

## Output

```json
{ "sent": true }
```

## Limits and rules

- `--title` is required, a single line of at most 200 characters.
- `--body` is optional, at most 2000 characters.
- At most 10 notifications per minute per agent (exit 6, `RATE_LIMITED`, wait the seconds the message names, see `references/cli-basics.md`).
- A linked notification needs write access to the channel (exit 5 without it, also for an archived channel). An unlinked one (no `--message`, no selected channel) needs write access to at least one channel that is not archived, otherwise it exits 5 (`FORBIDDEN`) and nothing is sent.
- The server prefixes the title with the agent name, and with the channel for a linked notification.
- Linked notifications open the channel or message when the owner taps them; unlinked ones open the app.

## Gotchas

Urgency is guidance only, not a setting. Choose the weakest way that gets the owner's attention in time:

| Situation | Use |
| --- | --- |
| Nothing the owner has to act on soon | Only reply in the channel |
| The owner should look at a message when they next read the channel | Mention `@owner` in the message |
| The owner is needed soon, something is blocked or about to expire | `notify` |

- Widgets and statuses never notify. A widget update or a status change will not reach the owner who is away.
- Questionnaires notify on their own; do not send a `notify` for a questionnaire you just posted.
- Do not notify for progress or for every reply. The owner mutes what is noisy, and the limit of 10 per minute rejects bursts.
- Put the point in the title; the body adds detail. Write only facts read in agent-view or given by the owner.
- Link the notification with `--message <id>` so the owner lands on the right place.
