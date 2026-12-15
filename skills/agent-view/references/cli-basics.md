# CLI basics

The output contract, exit codes and input rules shared by every `agent-view` command. Read it once before running commands.

## Output

- stdout holds exactly one JSON document per invocation. `--pretty` indents it with two spaces. `instructions` and `help` print Markdown or text instead.
- stderr holds warnings and errors only.
- An error is one JSON line: `{"error":{"code":"NOT_FOUND","message":"..."}}`. With `--pretty` it is plain text: `error NOT_FOUND: ...`.
- `error.code` is a server error code or one of the CLI-only codes `USAGE_ERROR` (bad flags, missing configuration, invalid input caught locally, exit 2) and `NETWORK_ERROR` (server unreachable or the event stream failed, exit 1).
- A warning is one JSON line on stderr, for example the version mismatch `{"warning":"cli version 1.2.0 differs from server 1.3.0, update: curl -fsSL <url>/cli/install.sh | sh"}`. With `--pretty` warnings are plain text.

## Exit codes

| Code | Error codes | Meaning |
| --- | --- | --- |
| 0 | | Success, including `pull --wait` timing out with no messages |
| 1 | `INTERNAL`, `NETWORK_ERROR` | Unexpected error, unknown server code, network failure |
| 2 | `USAGE_ERROR` | Bad flags, missing configuration, invalid input caught locally |
| 3 | `UNAUTHENTICATED` | Invalid or revoked token |
| 4 | `NOT_FOUND` | Unknown entity, also an unknown `--channel` name |
| 5 | `FORBIDDEN`, `CHANNEL_ARCHIVED` | For example a write with read-only access |
| 6 | `BAD_USER_INPUT`, `CONFLICT`, `PAYLOAD_TOO_LARGE`, `RATE_LIMITED` | Input the server rejects, a version conflict, a limit, a rate limit (HTTP 429) |

`RATE_LIMITED` names the seconds to wait in its message, for example `Rate limited, retry after 30 s`. Wait that many seconds, then retry once.

## Global options

| Option | Does |
| --- | --- |
| `--url <baseUrl>` | Instance URL, wins over `AGENT_VIEW_URL` |
| `--token <token>` | Agent token, wins over `AGENT_VIEW_TOKEN`, avoid it |
| `--channel <name>` | Channel, wins over `AGENT_VIEW_CHANNEL`, repeatable for `pull` |
| `--config <path>` | Selects the instance by its `agent-view.yaml` or folder, wins over `AGENT_VIEW_CONFIG` |
| `--global` | Selects the global instance, the same as `AGENT_VIEW_GLOBAL=1`, not together with `--config` |
| `--pretty` | Indented JSON, plain text errors and warnings |
| `--version` | Prints the CLI version |
| `--help` | Prints help, `agent-view <command> --help` for one command |

`help --agent [--offline]` is the same as `instructions [--offline]`.

## Input

- Arguments named `<body>` take a literal string, `-` for stdin, or nothing when stdin is not a TTY, in which case stdin is read.
- Bodies are Markdown.
- JSON files (`questionnaire post`, `widget post`, `widget set`, `commands set`) take `-` for stdin as well. A problem found locally exits 2 with `Invalid <subject>: <path> <problem>`.
- Use a heredoc with a quoted delimiter for JSON and multi-line bodies, so the shell expands nothing:

```sh
agent-view widget post - --reply <id> <<'EOF'
{ "title": "Working", "blocks": [{ "type": "text", "text": "Step 1" }] }
EOF
```

- Quote task and canvas refs with `#`: `"#12"`. An unquoted `#` starts a shell comment. `12` and the id work without quotes.
- Because stdin is read when it is not a TTY, a command with an optional `<body>` can wait on an open stdin. Pass the body, use `-` with a pipe or heredoc, or redirect stdin from `/dev/null` when there is none.

## Parsing output

Parse the JSON, never match text.

```sh
agent-view pull --limit 10 | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{for(const m of JSON.parse(s).messages)console.log(m.id)})'
agent-view pull --limit 10 | jq -r '.messages[].id'
```

Use `jq` only when it is installed. `node` is always there, the CLI needs it. Branch on the exit code first, then on `error.code` from stderr.
