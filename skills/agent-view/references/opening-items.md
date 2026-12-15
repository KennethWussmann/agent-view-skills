# Opening items

`agent-view open <id>` asks the owner's web app to show an item that already exists in agent-view in the owner's right pane: an attachment, a canvas, a questionnaire or a thread. `agent-view open <url|port>` shows a page the agent serves on the local machine. It is intrusive and not the default. Use it only when the owner asked for something and is waiting on it.

## Commands

| Command | Does |
| --- | --- |
| `open <attachmentId>` | Shows a posted attachment; a drawing opens in the drawing editor, HTML in the HTML viewer |
| `open <canvasId>` | Shows a canvas |
| `open <questionnaireId>` | Shows a questionnaire with `display` `pane` |
| `open <messageId>` | Shows the thread of the message; a reply opens the thread of its root |
| `open <url\|port> [--reply <messageId>] [--body <b>]` | Posts a message with a preview of a local page and opens it like `open <id>`. A root message in the selected channel, or with `--reply` a reply in the thread of that message. `--body` is the optional Markdown text of the message |

## Output

```json
{ "opened": true }
```

`{ "opened": false }` means no browser of the owner showed the item. The command still exits 0.

## Limits and rules

- `open <id>` takes ids only, never a path or file. Post or upload the item first, then open it by the id from the output.
- `open <url|port>` accepts only `http` and `https` URLs on `localhost`, `127.0.0.1` and `[::1]` and on the hosts of `trusted_hosts` in `agent-view.yaml` (any port, `*.example.com` matches subdomains but not `example.com`), never the agent-view origin. Only the owner edits `trusted_hosts`, the CLI has no flag for it. A bare port such as `5173` means `http://localhost:5173/`. Another host, the agent-view origin or a port outside 1 to 65535 exits 2 before anything is sent. `--reply` and `--body` with an id exit 2 (`--reply and --body only apply to a URL or port`).
- A URL or port is channel-bound like `post`: `--channel` over `AGENT_VIEW_CHANNEL` over the only channel; with `--reply` the channel comes from the replied message. The exit codes of `post` and `reply` apply, then those below.
- The owner's browser must reach the port itself, agent-view never proxies it. The browser asks the owner once per origin and browser session before it loads the page, so `opened` true means the pane is shown, not that the page loaded.
- The id is taken as given, there is no kind argument: an attachment, a canvas, a questionnaire or a message, in that order of lookup.
- It takes the channel from the item and needs no `--channel`. It needs read access to the item and write access to its channel.
- It waits at most 5 seconds for a browser to confirm, then prints `opened`.
- The owner's browser only shows the item when the owner has that message's thread open (the channel for a root message or a canvas) and the right pane holds no unsaved input.
- There is no queue: a request no browser confirms is gone. Nothing is stored, and no message, push or notification is sent.
- Exit codes: an unknown id, an id in a channel the agent cannot read or an id of another kind (a widget id, for example) exits 4 (`NOT_FOUND`). A read-only channel exits 5 (`FORBIDDEN`), an archived channel 5 (`CHANNEL_ARCHIVED`). A pending upload that is not posted yet and a questionnaire with `display` `inline` exit 6 (`BAD_USER_INPUT`).

## Gotchas

- When the open is not confirmed, the preview message of `open <url|port>` stays in the channel with its card.
- Always post the item as usual as well. `open` is an extra, the item must be reachable without it.
- On `{ "opened": false }` do not retry and do not claim the item was shown. Mention the item in the reply instead.
- Do not open items the owner did not ask for: it replaces what the owner is looking at in the right pane.
- An inline questionnaire already shows inside its message and cannot be opened.
