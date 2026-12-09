# 02 Scripts and tests

All scripts are POSIX `sh`: first line `#!/bin/sh`, then `set -eu`, executable (`chmod +x`, mode `100755` in git), no comments, no bashisms, clean under `shellcheck --shell=sh`. They run with `sh <path>` as well as directly. No script reads `AGENT_VIEW_TOKEN` beyond testing that it is non-empty, and none prints, logs or writes it.

## Skill scripts

Both live in `skills/agent-view/scripts/` and ship with the skill.

### install.sh

Installs the agent-view CLI from the instance the owner named.

Usage: `sh scripts/install.sh [--update]`.

1. Arguments: none or `--update`. Anything else prints `install.sh: unknown argument '<arg>', usage: install.sh [--update]` to stderr and exits 2.
2. Without `--update`, when `command -v agent-view` finds the CLI, it prints `agent-view is already installed: <path> (<version>)` (`<version>` from `agent-view --version`) and exits 0 without any download.
3. `AGENT_VIEW_URL` unset or empty: stderr `install.sh: AGENT_VIEW_URL is not set, ask the owner for the agent-view URL and export it`, exit 2. A value that does not start with `http://` or `https://`: stderr `install.sh: AGENT_VIEW_URL must start with http:// or https://`, exit 2. Trailing `/` characters are removed.
4. It downloads `<url>/cli/install.sh` with `curl -fsSL`, or with `wget -qO-` when `curl` is missing. Neither present: stderr `install.sh: curl or wget is required`, exit 1. A failed download: stderr `install.sh: download of <url>/cli/install.sh failed`, exit 1.
5. It runs the downloaded installer with `sh`, so the installer's output (the installed path and version, the `PATH` hint) reaches stdout and `AGENT_VIEW_INSTALL_DIR` is honoured. A failing installer: stderr `install.sh: the agent-view installer failed`, exit 1. Otherwise exit 0.

### doctor.sh

Checks the setup deterministically and prints one JSON document, so the agent asks the owner for exactly what is missing instead of guessing.

Usage: `sh scripts/doctor.sh [--require <channel>:<read|write>]...`.

Arguments: `--require` takes the next argument, `<channel>:read` or `<channel>:write`, where `<channel>` is non-empty, has no `:` and a leading `#` is removed. A malformed value prints `doctor.sh: --require takes <channel>:read or <channel>:write, got '<value>'` to stderr and exits 2. Any other argument prints `doctor.sh: unknown argument '<arg>', usage: doctor.sh [--require <channel>:<read|write>]...` and exits 2. Usage errors print no JSON.

Checks, in this order. Each failed check adds one problem; later checks that need an earlier one are skipped:

| Step | Check | Problem code | `fix` |
| --- | --- | --- | --- |
| 1 | `node` is on `PATH` | `NODE_MISSING` | `Install Node.js 24 or newer` |
| 1 | the major version of `node --version` is 24 or more | `NODE_TOO_OLD` | `Install Node.js 24 or newer` |
| 2 | `agent-view` is on `PATH` | `CLI_MISSING` | `Run scripts/install.sh with AGENT_VIEW_URL set` |
| 3 | `AGENT_VIEW_URL` is set and non-empty | `URL_MISSING` | `Ask the owner for the agent-view URL and export AGENT_VIEW_URL` |
| 3 | it starts with `http://` or `https://` | `URL_INVALID` | `Export AGENT_VIEW_URL as an http or https URL` |
| 4 | `AGENT_VIEW_TOKEN` is set and non-empty | `TOKEN_MISSING` | `Ask the owner to create an agent token and to export AGENT_VIEW_TOKEN in this environment` |
| 5 | `agent-view whoami` exits 0 (only when steps 1 to 4 found no problem) | exit 3: `TOKEN_REJECTED`; exit 1: `SERVER_UNREACHABLE`; any other non-zero exit: `WHOAMI_FAILED` | `Ask the owner for a new agent token`; `Check AGENT_VIEW_URL and that the server is reachable`; `Run agent-view whoami and read the error` |
| 6 | the agent has at least one channel | `NO_CHANNELS` | `Ask the owner to grant this agent access to a channel in the channel settings` |
| 7 | `AGENT_VIEW_CHANNEL`, when set (leading `#` removed), is one of the agent's channels | `CHANNEL_NOT_ACCESSIBLE` | `Ask the owner to grant access to <channel>, or export AGENT_VIEW_CHANNEL with one of the listed channels` |
| 8 | each `--require` channel, in argument order, is one of the agent's channels | `CHANNEL_MISSING` | `Ask the owner to grant <access> access to <channel>` |
| 8 | a `--require <channel>:write` channel has `write` access | `CHANNEL_READ_ONLY` | `Ask the owner to grant write access to <channel>` |

Steps 6 to 8 run only when step 5 succeeded. The `message` of a problem is one sentence that names the value checked (the channel, the node version, the exit code and the CLI's `error.code` for `WHOAMI_FAILED`), never the token.

Output: one line of JSON on stdout, keys in this order:

```json
{"ok":false,"cli":{"path":"/home/me/.local/bin/agent-view","version":"0.1.0"},"node":"v24.3.0","url":"https://chat.example.com","tokenSet":true,"channel":"general","agent":"helper","serverVersion":"0.1.0","channels":[{"name":"general","access":"write"},{"name":"archive","access":"read"}],"problems":[{"code":"CHANNEL_READ_ONLY","message":"The channel archive is read only for agent helper.","fix":"Ask the owner to grant write access to archive"}],"warnings":[]}
```

| Key | Value |
| --- | --- |
| `ok` | `true` when `problems` is empty |
| `cli` | `path` from `command -v agent-view` and `version` from `agent-view --version`, both `null` when the CLI is missing |
| `node` | `node --version`, `null` when missing |
| `url` | `AGENT_VIEW_URL` without trailing `/`, `null` when unset or empty |
| `tokenSet` | whether `AGENT_VIEW_TOKEN` is non-empty |
| `channel` | `AGENT_VIEW_CHANNEL` without a leading `#`, `null` when unset or empty |
| `agent`, `serverVersion` | from `whoami`, `null` when it did not run or failed |
| `channels` | `name` and `access` (`read` or `write`) of every channel from `whoami`, in its order, `[]` when it did not run or failed |
| `problems` | `{ code, message, fix }` in check order |
| `warnings` | the text of every `{"warning": "..."}` line the CLI wrote to stderr during `whoami` (the version mismatch warning) |

The JSON is valid also when `node` is missing: the script escapes strings itself (`\`, `"` and control characters). It may use `node` to read the `whoami` output when `node` is present. Exit 0 when `ok`, 1 otherwise.

## Repository scripts

They live in `scripts/` at the repository root and never ship with a skill.

### validate-skills.sh

Usage: `sh scripts/validate-skills.sh [<root>]`. `<root>` defaults to the parent directory of the script's directory. Needs `node` for JSON syntax; without it, stderr `validate-skills: node is required` and exit 2.

Checks, every problem one line on stderr as `<path relative to root>: <problem>` (with `:<line>` after the path for links), all problems reported:

| Check | Problem |
| --- | --- |
| every entry of `skills/` is a directory | `only skill directories belong in skills/` |
| every skill directory has `SKILL.md` | `missing SKILL.md` |
| line 1 of `SKILL.md` is exactly `---` | `frontmatter must start on line 1 with ---` |
| a later line is exactly `---` | `frontmatter is not closed with ---` |
| the block has a `name:` line | `name is missing` |
| the name matches `^[a-z0-9]+(-[a-z0-9]+)*$` and has at most 64 characters | `name '<name>' must be 1 to 64 characters of a-z, 0-9 and single hyphens inside` |
| the name equals the directory name | `name '<name>' must equal the directory name '<dir>'` |
| the block has a `description:` line with a non-empty value | `description is missing` |
| the description has at most 1024 characters (`wc -m`) | `description has <n> characters, at most 1024` |
| `SKILL.md` has fewer than 500 lines | `SKILL.md has <n> lines, must be fewer than 500` |
| every `*.json` file under `skills/` and `package.json` (when present) parses with `JSON.parse` | `invalid JSON (<parser message>)` |
| every relative Markdown link resolves | `dead link '<target>'` |
| no Markdown link is an absolute path | `link '<target>' must be relative` |

`name:` and `description:` values are the rest of the line after the key and one or more spaces, with one surrounding pair of `"` or `'` removed.

Markdown links: every `*.md` file under `<root>`, without the top-level `.git/`, `.cache/` and `node_modules/`. Inline links `[text](target)` and images `![alt](target)` count, outside fenced code blocks (a line starting with three backticks or three tildes opens and closes one) and outside inline code spans. A target of `http://`, `https://`, `mailto:` or `#...`, or one containing `://`, is skipped. A ` "title"` part and surrounding `<` `>` are removed, then the `#fragment` and `?query`. The rest resolves against the directory of the file and must exist as a file or directory.

Result: no problems prints `validate-skills: OK, <s> skills, <m> Markdown files` on stdout and exits 0. Otherwise it prints `validate-skills: <k> problems` on stderr after the problem lines and exits 1. A repository without skills is valid.

### check-templates.sh

Usage: `sh scripts/check-templates.sh [<root>]`, root as for `validate-skills.sh`.

When `agent-view` is not on `PATH`, it prints `check-templates: skipped, agent-view CLI not found` and exits 0.

Otherwise it runs the CLI's own file check on every template, with flags that override any `AGENT_VIEW_*` variable and a URL no request can reach (port 9 is blocked by the fetch standard):

- `skills/*/assets/widgets/*.json`: `agent-view --url http://127.0.0.1:9 --token avt_template_check widget set 01JD0000000000000000000000 <file>`
- `skills/*/assets/questionnaires/*.json`: `agent-view --url http://127.0.0.1:9 --token avt_template_check questionnaire post <file> --reply 01JD0000000000000000000000`

The CLI checks a file completely before it sends anything and exits 2 (`USAGE_ERROR`) on a problem. Exit 2 is a problem `<path>: <stderr of the CLI>` on stderr. Any other exit code (the expected one is 1, `NETWORK_ERROR`) means the file passed. For questionnaires the CLI checks the shape only, the server rules are checked by review (01, Templates).

Result: `check-templates: OK, <n> templates` and exit 0, or `check-templates: <k> problems` on stderr and exit 1.

### test.sh

Usage: `sh scripts/test.sh`. Runs every `tests/*.test.sh` of the repository in name order with `sh`, prints `PASS <file>` or `FAIL <file>` per file followed by its output on failure, then `test: <p> passed, <f> failed`. Exit 1 when any failed, else 0.

## Tests

Each `tests/<name>.test.sh` is POSIX `sh`, needs no network and no real agent-view server or token, writes only below `.cache/tests/<name>/` of the repository (removed and recreated at its start), and exits non-zero on the first failed assertion with a line `FAIL: <case>: <what>`. Stub commands are small `sh` scripts written into a stub directory that is put first on `PATH`. Cases that need a command to be missing use `PATH=<stub dir>:/usr/bin:/bin`, with a symlink to the real `node` in the stub directory when the case needs `node`.

| File | Cases |
| --- | --- |
| `validate-skills.test.sh` | the repository itself passes; a valid fixture skill passes; one fixture per problem of the validate-skills table fails with exit 1 and its exact problem line (missing `SKILL.md`, file in `skills/`, no opening fence, no closing fence, no name, name with upper case, name with `--`, name 65 characters, name not equal to the directory, no description, description of 1025 characters, `SKILL.md` of 500 lines, invalid JSON, dead link, absolute link); a link inside a fenced code block, inside an inline code span, an `https://` link, a `#fragment` link and a link with a fragment to an existing file are not problems; a 1024 character description and a 499 line `SKILL.md` pass |
| `check-templates.test.sh` | without `agent-view` on `PATH` it prints the skipped line and exits 0; with a stub that exits 1 every template passes and the stub received the exact arguments above; with a stub that exits 2 for one file that file is reported with the stub's stderr and the script exits 1 |
| `install.test.sh` | an installed stub CLI: the already-installed line, exit 0 and no download; `--update` downloads anyway; unset URL and a URL without scheme exit 2 with their messages; a URL with a trailing `/` downloads `<url>/cli/install.sh` without a double slash; a failing `curl` stub exits 1 with the download message; a failing installer exits 1 with its message; an unknown argument exits 2; with `AGENT_VIEW_TOKEN=avt_secret_test` the string never appears in stdout or stderr of any case |
| `doctor.test.sh` | all good: `ok` true, exit 0, every key in order; each problem code of the doctor table with its scenario and exit 1 (`NODE_MISSING` and `NODE_TOO_OLD` through stubs of `node`, `CLI_MISSING` without the CLI); `WHOAMI_FAILED` names the CLI's `error.code`; steps 6 to 8 skipped after a failed `whoami`; the version warning lands in `warnings`; a channel with a leading `#` in `AGENT_VIEW_CHANNEL` and in `--require` is matched without it; both usage errors exit 2 without JSON; every printed document parses with `JSON.parse`; with `AGENT_VIEW_TOKEN=avt_secret_test` the string never appears in any output |
