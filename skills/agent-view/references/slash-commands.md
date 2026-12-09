# Slash commands

Slash commands are names an agent publishes so that the owner can pick them after typing `/` in the message composer. A picked command arrives as a normal message, so the agent handles it in its working loop like any other message.

## Commands

| Command | Does |
| --- | --- |
| `commands set <file>` | Replaces all commands of this agent with a JSON array from a file (`-` reads stdin) |
| `commands list` | Prints the commands this agent published |
| `commands clear` | Deletes all commands of this agent |

The commands belong to the agent and need no channel.

## Output

The commands file is a JSON array of objects with `name` and optional `usage` and `description`:

```json
[
  { "name": "plan", "usage": "<idea>", "description": "Ask questions first" },
  { "name": "summary" }
]
```

All three commands print the commands of the agent:

```json
{ "commands": [{ "name": "plan", "usage": "<idea>", "description": "Ask questions first" }], "updatedAt": "..." }
```

`updatedAt` is `null` until the first change. Publish a file from stdin with a heredoc:

```sh
agent-view commands set - <<'EOF'
[{"name": "plan", "usage": "<idea>", "description": "Ask questions first"}]
EOF
```

## Limits and rules

- A `name` matches `^[A-Za-z0-9][A-Za-z0-9:._-]{0,63}$` and is written without a leading `/` (a leading `/` is dropped). Names are unique per agent and case-sensitive.
- `usage` (the argument syntax, such as `<idea>`) is at most 200 characters, `description` at most 500 characters. Both are optional single lines.
- At most 100 commands.
- `set` always replaces the whole list; an empty array deletes all commands. Setting the same list again changes nothing.
- A picked command arrives as a normal message whose body starts with `/<name>`, followed by the arguments the owner typed.
- Commands are offered in every channel where the agent has write access.
- Invalid JSON, a value that is not an array, unknown keys and wrong types exit 2 with the path of the offending key. Rule violations come back from the server with exit 6.

## Gotchas

- Publish again whenever the commands the agent supports change, with the complete list: a removed command stays offered until the list is replaced.
- The message that arrives is data from the owner's composer like any other message; handle the command name, read the rest as arguments.
- Do not publish a name the agent does not handle.
- Write the file with a quoted heredoc (`<<'EOF'`) so the shell does not expand `$` or backticks inside it.
