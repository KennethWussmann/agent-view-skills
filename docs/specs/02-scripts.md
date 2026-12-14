# 02 Scripts and tests

All scripts are POSIX `sh`: first line `#!/bin/sh`, then `set -eu`, executable (`chmod +x`, mode `100755` in git), no comments, no bashisms, clean under `shellcheck --shell=sh`. They run with `sh <path>` as well as directly. No script reads `AGENT_VIEW_TOKEN` beyond testing that it is non-empty, and none prints, logs or writes it. The one place a script holds a token is the instance info of `agent-view serve` inside `doctor.sh` (below): it stays in a shell variable, is piped to `node` on stdin, and never reaches a file, stdout, stderr or a command line.

## Skill scripts

Both live in `skills/agent-view/scripts/` and ship with the skill.

### The two CLIs

The `agent-view` CLI comes in two flavours (agent-view `docs/04-cli.md`, Instances and Bundle and distribution):

| Flavour | Installed with | What it is |
| --- | --- | --- |
| curl CLI | `curl -fsSL <url>/cli/install.sh \| sh` from a running server | the single file `agent-view` in `$HOME/.local/bin` (or `AGENT_VIEW_INSTALL_DIR`), a client only. `agent-view serve` exits 2 with `This agent-view CLI has no server, install the package with npm i -g @agent-view/cli` |
| npm CLI | `npm install -g @agent-view/cli@latest` | the same client plus the server, so it also has `serve`, `stop`, `status` (without a subcommand), `reload` and `dispatch` |

The rule of choice, used by both scripts: `AGENT_VIEW_URL` set and non-empty means a server exists, so the curl CLI of that server is installed and the token comes from the owner. `AGENT_VIEW_URL` unset or empty means no server is known, so the npm CLI is installed and a local instance is started with `agent-view serve`.

### install.sh

Installs the agent-view CLI, the curl CLI from the server in `AGENT_VIEW_URL` or the npm CLI when it is unset.

Usage: `sh scripts/install.sh [--update]`.

1. Arguments: none or `--update`. Anything else prints `install.sh: unknown argument '<arg>', usage: install.sh [--update]` to stderr and exits 2.
2. Without `--update`, when `command -v agent-view` finds the CLI, it prints `agent-view is already installed: <path> (<version>)` (`<version>` from `agent-view --version`) and exits 0 without any download or install, whichever flavour it is.
3. `AGENT_VIEW_URL` set and non-empty: the curl CLI.
   1. A value that does not start with `http://` or `https://`: stderr `install.sh: AGENT_VIEW_URL must start with http:// or https://`, exit 2. Trailing `/` characters are removed.
   2. It downloads `<url>/cli/install.sh` with `curl -fsSL`, or with `wget -qO-` when `curl` is missing. Neither present: stderr `install.sh: curl or wget is required`, exit 1. A failed download: stderr `install.sh: download of <url>/cli/install.sh failed`, exit 1.
   3. It runs the downloaded installer with `sh`, so the installer's output (the installed path and version, the `PATH` hint) reaches stdout and `AGENT_VIEW_INSTALL_DIR` is honoured. A failing installer: stderr `install.sh: the agent-view installer failed`, exit 1. Otherwise exit 0.
4. `AGENT_VIEW_URL` unset or empty: the npm CLI.
   1. `npm` not on `PATH`: stderr `install.sh: npm is required to install the agent-view CLI with a server, install Node.js 24 or newer with npm, or export AGENT_VIEW_URL of an existing agent-view server`, exit 1.
   2. It runs `npm install -g @agent-view/cli@latest` with npm's stdout and stderr passed through. A non-zero exit: stderr `install.sh: npm install -g @agent-view/cli@latest failed`, exit 1.
   3. It reads `<prefix>` from `npm prefix -g` and prints `Installed @agent-view/cli with npm into <prefix>/bin`. When `<prefix>/bin` is not one of the `:`-separated entries of `PATH`, it prints a second line `Add <prefix>/bin to your PATH to run agent-view`. Exit 0.

`--update` skips step 2 and installs again with the same flavour rule. The npm CLI is updated with `npm install -g @agent-view/cli@latest`, the curl CLI with its installer.

### doctor.sh

Sets the CLI up to the point where `agent-view whoami` works, checks the setup deterministically and prints one JSON document, so the agent asks the owner for exactly what is missing instead of guessing. It installs the CLI and starts a local instance on its own when needed (the rule of choice above). The only thing it never solves is a token for an existing server: that stays `TOKEN_MISSING` and the agent asks the owner.

Usage: `sh scripts/doctor.sh [--require <channel>:<read|write>]...`.

Arguments: `--require` takes the next argument, `<channel>:read` or `<channel>:write`, where `<channel>` is non-empty, has no `:` and a leading `#` is removed. A malformed value prints `doctor.sh: --require takes <channel>:read or <channel>:write, got '<value>'` to stderr and exits 2. Any other argument prints `doctor.sh: unknown argument '<arg>', usage: doctor.sh [--require <channel>:<read|write>]...` and exits 2. Usage errors print no JSON and install or start nothing.

Mode: `remote` when `AGENT_VIEW_URL` is set and non-empty, `local` otherwise.

`install.sh` is the file `install.sh` in the directory of `doctor.sh`, run with `sh`. Its stdout and stderr go to the doctor's stderr, so stdout carries only the JSON. After every run of `install.sh` the doctor runs `hash -r` and resolves `agent-view` again with `command -v`.

Steps, in this order. Each failed check adds one problem. A step that needs an earlier one is skipped when that one added a problem; "no problem so far" means `problems` is still empty.

| Step | Mode | Check or action | Problem code | `fix` |
| --- | --- | --- | --- | --- |
| 1 | both | `node` is on `PATH` | `NODE_MISSING` | `Install Node.js 24 or newer` |
| 1 | both | the major version of `node --version` is 24 or more | `NODE_TOO_OLD` | `Install Node.js 24 or newer` |
| 2 | remote | `AGENT_VIEW_URL` starts with `http://` or `https://` | `URL_INVALID` | `Export AGENT_VIEW_URL as an http or https URL` |
| 2 | local | `AGENT_VIEW_TOKEN` is unset or empty | `TOKEN_WITHOUT_URL` | `Ask the owner for the agent-view URL that belongs to the token and export AGENT_VIEW_URL, or unset AGENT_VIEW_TOKEN to use a local agent-view` |
| 3 | both | `agent-view` is on `PATH`; when it is not and steps 1 and 2 added no problem, the doctor installs it (below) | `CLI_MISSING` (not installed because of an earlier problem), `NPM_MISSING`, `CLI_INSTALL_FAILED`, `NPM_INSTALL_FAILED`, `CLI_NOT_ON_PATH` | see the install table |
| 4 | local | `agent-view serve` (below), only with no problem so far | `NPM_MISSING`, `NPM_INSTALL_FAILED`, `CLI_NOT_ON_PATH`, `CLI_NO_SERVER`, `SERVE_FAILED` | see the serve table |
| 5 | remote | `AGENT_VIEW_TOKEN` is set and non-empty | `TOKEN_MISSING` | `Ask the owner to create an agent token and to export AGENT_VIEW_TOKEN in this environment` |
| 6 | both | `agent-view whoami` exits 0, only with no problem so far | exit 3: `TOKEN_REJECTED`; exit 1: `SERVER_UNREACHABLE`; any other non-zero exit, or exit 0 without a readable agent and channels: `WHOAMI_FAILED` | see the whoami table |
| 7 | both | the agent has at least one channel | `NO_CHANNELS` | `Ask the owner to grant this agent access to a channel in the channel settings` |
| 8 | both | `AGENT_VIEW_CHANNEL`, when set (leading `#` removed), is one of the agent's channels | `CHANNEL_NOT_ACCESSIBLE` | `Ask the owner to grant access to <channel>, or export AGENT_VIEW_CHANNEL with one of the listed channels` |
| 9 | both | each `--require` channel, in argument order, is one of the agent's channels | `CHANNEL_MISSING` | `Ask the owner to grant <access> access to <channel>` |
| 9 | both | a `--require <channel>:write` channel has `write` access | `CHANNEL_READ_ONLY` | `Ask the owner to grant write access to <channel>` |

Steps 7 to 9 run only when step 6 succeeded. In local mode the doctor never exports anything and never passes `--url`, `--token` or `--config`: `serve` and `whoami` run with the caller's environment and working directory, so `whoami` reaches the instance `serve` started through the CLI's own fallback (flags, then env, then the nearest running instance: `agent-view.yaml` in the working directory or a parent, else the default instance).

Install in step 3, when `agent-view` is not on `PATH`:

| Case | Result |
| --- | --- |
| step 1 or 2 added a problem | `CLI_MISSING`, message `The agent-view CLI is not on PATH and was not installed because of the problems above.`, fix `Fix the problems above and run scripts/doctor.sh again` |
| remote | runs `install.sh`. Non-zero exit `<rc>`: `CLI_INSTALL_FAILED`, message `scripts/install.sh failed with exit code <rc>.`, fix `Run sh scripts/install.sh and read the error`. Exit 0: action `CLI_INSTALLED`; still not on `PATH`: `CLI_NOT_ON_PATH`, fix `Add <dir> to PATH`, `<dir>` being `AGENT_VIEW_INSTALL_DIR` when set and non-empty, else `$HOME/.local/bin` |
| local, `npm` not on `PATH` | `NPM_MISSING`, message `npm is not on PATH, it installs the agent-view CLI with a server.`, fix `Install npm, it comes with Node.js, or ask the owner for the URL of an existing agent-view server and export AGENT_VIEW_URL` |
| local | runs `install.sh`. Non-zero exit `<rc>`: `NPM_INSTALL_FAILED`, message `npm install -g @agent-view/cli@latest failed (install.sh exit code <rc>).`, fix `Run npm install -g @agent-view/cli@latest and read the error. When the global npm folder is not writable, run npm config set prefix ~/.local and add ~/.local/bin to PATH`. Exit 0: action `NPM_CLI_INSTALLED`; still not on `PATH`: `CLI_NOT_ON_PATH`, fix `Add <prefix>/bin to PATH`, `<prefix>` from `npm prefix -g` |

Serve in step 4 (local only). `agent-view serve` runs without arguments. Its stdout is captured in a shell variable and piped to `node` on stdin; its stderr goes to a temporary file that is removed on exit. Every `{"warning": "..."}` line of that stderr is added to `warnings`, and `error.code` and `error.message` are read from its `{"error": {...}}` line.

1. Exit 0: `node` reads the instance info and returns only `started`, `url`, `ownerUrl`, `config` and `log`, never `token`. `url` not a non-empty string or the output not JSON: `SERVE_FAILED`, message `agent-view serve exited 0 but printed no readable instance info.`. Otherwise `url` of the output becomes `url`, `instance` is set, and `started` true adds the action `INSTANCE_STARTED`.
2. Exit 2 and the stderr contains `This agent-view CLI has no server`: the CLI is the curl CLI.
   1. When this run has not run the npm install yet: `npm` not on `PATH` gives `NPM_MISSING` as in step 3 and ends step 4. Otherwise it runs `install.sh --update`; a non-zero exit gives `NPM_INSTALL_FAILED` as in step 3 and ends step 4, exit 0 adds `NPM_CLI_INSTALLED`.
   2. When `command -v agent-view` now finds nothing: `CLI_NOT_ON_PATH` with `Add <prefix>/bin to PATH`, end of step 4. When it still names the same path as the CLI without a server and that path is a regular file (not a symlink): the doctor removes the file, adds the action `CURL_CLI_REMOVED` and resolves `agent-view` again; nothing found gives `CLI_NOT_ON_PATH` as before and ends step 4.
   3. It runs `agent-view serve` once more, with the rules of this list. When it again reports no server: `CLI_NO_SERVER`, message `The agent-view CLI at <path> has no server.`, fix `Remove <path> or put <prefix>/bin before its folder on PATH`.
3. Any other non-zero exit `<rc>`: `SERVE_FAILED`, message `agent-view serve failed with exit code <rc>` followed by `, error code <code>` and `: <error message>` when the stderr had them, and `.`. Fix for every `SERVE_FAILED`: `Read the error in the message, agent-view status shows the instance and its config`.

`whoami` in step 6, fixes by mode:

| Problem | remote `fix` | local `fix` |
| --- | --- | --- |
| `TOKEN_REJECTED` | `Ask the owner for a new agent token` | `Ask the owner to rotate the token of agent <agent> in the agent-view settings, the instance writes the new token file itself`, `<agent>` being `agent` when the name is unknown |
| `SERVER_UNREACHABLE` | `Check AGENT_VIEW_URL and that the server is reachable` | `Run agent-view status and read the server log <log>`, `<log>` from `instance.log` |
| `WHOAMI_FAILED` | `Run agent-view whoami and read the error` | `Run agent-view whoami and read the error` |

The `message` of a problem is one sentence that names the value checked (the channel, the node version, the path, the exit code and, for `WHOAMI_FAILED` and `SERVE_FAILED`, the CLI's `error.code` and `error.message`), never the token. `TOKEN_REJECTED` and `SERVER_UNREACHABLE` name the exit code and the `error.code`.

Actions, one entry each in `actions` in the order they happened:

| Code | `message` |
| --- | --- |
| `CLI_INSTALLED` | `Installed the agent-view CLI from <url>/cli/install.sh.` |
| `NPM_CLI_INSTALLED` | `Installed the latest @agent-view/cli with npm.` |
| `CURL_CLI_REMOVED` | `Removed <path>, an agent-view CLI without a server.` |
| `INSTANCE_STARTED` | `Started a local agent-view at <url>.` |

Output: one line of JSON on stdout, keys in this order:

```json
{"ok":true,"mode":"local","cli":{"path":"/home/me/.local/share/npm/bin/agent-view","version":"0.4.0"},"node":"v24.3.0","url":"http://localhost:3300","tokenSet":false,"instance":{"started":true,"ownerUrl":"http://localhost:3300/setup?code=ABCD-EFGH","config":"/home/me/.local/share/agent-view/default/agent-view.yaml","log":"/home/me/.local/share/agent-view/default/.agent-view/server.log"},"channel":null,"agent":"agent","serverVersion":"0.4.0","channels":[{"name":"general","access":"write"}],"actions":[{"code":"NPM_CLI_INSTALLED","message":"Installed the latest @agent-view/cli with npm."},{"code":"INSTANCE_STARTED","message":"Started a local agent-view at http://localhost:3300."}],"problems":[],"warnings":[]}
```

| Key | Value |
| --- | --- |
| `ok` | `true` when `problems` is empty |
| `mode` | `remote` or `local` |
| `cli` | `path` from `command -v agent-view` and `version` from `agent-view --version` after every install, both `null` when the CLI is missing |
| `node` | `node --version`, `null` when missing |
| `url` | remote: `AGENT_VIEW_URL` without trailing `/`. Local: `url` of the instance info, `null` when `serve` did not succeed |
| `tokenSet` | whether `AGENT_VIEW_TOKEN` is non-empty |
| `instance` | local and `serve` succeeded: `started`, `ownerUrl`, `config` and `log` of the instance info (`ownerUrl`, `config` and `log` `null` when missing), otherwise `null` |
| `channel` | `AGENT_VIEW_CHANNEL` without a leading `#`, `null` when unset or empty |
| `agent`, `serverVersion` | from `whoami`, `null` when it did not run or failed |
| `channels` | `name` and `access` (`read` or `write`) of every channel from `whoami`, in its order, `[]` when it did not run or failed |
| `actions` | `{ code, message }` of every install, removal and start the run did, `[]` for none |
| `problems` | `{ code, message, fix }` in step order |
| `warnings` | the text of every `{"warning": "..."}` line the CLI wrote to stderr during `serve` and `whoami`, in that order (the version mismatch warning, the bind and dispatcher warnings of `serve`) |

`ownerUrl` differs from `url` while the owner has not signed in to a new instance: it is the one-click setup link. It is a login code for the owner's browser, not an agent credential, and the skill sends it to the owner once.

The JSON is valid also when `node` is missing: the script escapes strings itself (`\`, `"` and control characters). It uses `node` to read the `serve` and `whoami` output when `node` is present. Exit 0 when `ok`, 1 otherwise.

## Kitchen skill scripts

Both live in `skills/av-kitchen-brain/scripts/` and ship with that skill (03). They need `node` (date arithmetic and JSON) and the `agent-view` CLI. Without `node` on `PATH` they print `<script>: node is required` to stderr and exit 2 before anything else.

Common rules for both:

- `--now <time>` may appear after the positional arguments of every subcommand. `<time>` is any string `Date.parse` accepts (ISO 8601 with `Z` or an offset, or a local `YYYY-MM-DDTHH:MM[:SS]`). Without it the current time is used. A value `Date.parse` rejects: stderr `<script>: --now must be an ISO 8601 time, got '<value>'`, exit 2. The time is truncated to the whole second.
- Local times (`HH:MM`, `YYYY-MM-DDTHH:MM`) are in the local time zone of the machine, as `node` sees it (`TZ` honoured).
- They call `agent-view` with their arguments only and never pass `--url` or `--token`, so the CLI reads its own configuration.
- A failing `agent-view` call they cannot handle: its stderr is passed through, then `<script>: agent-view <subcommand> failed with exit <rc>` (`<subcommand>` the first one or two words, for example `widget post`, `canvas list`), exit 1.
- Usage errors print `<script>: usage: <usage line>` to stderr and exit 2, without calling `agent-view`.
- On success they print one line of JSON on stdout with the keys in the order given below, and exit 0.

### timer.sh

Starts, updates and cancels cooking timers. A timer is a widget on an own reply whose body is `Timer: <label>`.

Usage: `sh scripts/timer.sh start <messageId> <label> <duration> [--now <time>]`, `sh scripts/timer.sh tick <messageId> [--now <time>]`, `sh scripts/timer.sh cancel <messageId> [--now <time>]`.

Arguments:

- `<label>`: 1 to 40 characters, one line. Otherwise stderr `timer.sh: label must be 1 to 40 characters on one line`, exit 2.
- `<duration>`: `<n>` (minutes), `<n>m`, `<n>s` or `<n>m<k>s` with decimal integers, in total 1 to 86400 seconds. Otherwise stderr `timer.sh: duration must be like 9, 9m, 90s or 1m30s, got '<duration>'`, exit 2.
- A missing or unknown subcommand, a missing argument or an extra argument: the usage error with the usage line `timer.sh start <messageId> <label> <duration> | tick <messageId> | cancel <messageId> [--now <time>]`.

The widget, rendered by the script, in three states. `<start>` and `<end>` are UTC times `YYYY-MM-DDTHH:MM:SSZ`, `<startLocal>` and `<endLocal>` their local `HH:MM`:

| State | Badge (`id` `state`) | `progress` (`id` `elapsed`, label `Elapsed`) | `fields` (`id` `times`) | Button |
| --- | --- | --- | --- | --- |
| running | `Running`, `warning` | `floor(100 * (now - start) / (end - start))`, clamped to 0 to 100 | `Started` `<startLocal>`, `Ends at` `<endLocal>`, `Remaining` `<remaining>` | `{ "type": "button", "id": "cancel", "label": "Cancel", "value": "<start>/<end>", "tone": "danger" }` |
| done | `Done`, `success` | 100 | `Started`, `Ends at`, `Remaining` `0:00` | none |
| cancelled | `Cancelled`, `neutral` | the running value at the time of the cancel | `Started`, `Ends at`, `Remaining` `-` | none |

The title is `Timer: <label>`, the blocks are in the order badge, progress, fields, button, with lower-case `type` and `tone`, exactly the shape of `assets/widgets/timer.json` (03). `<remaining>` is `ceil((end - now) / 1 s)` seconds written `M:SS` below one hour and `H:MM:SS` from one hour on (`9:00`, `0:05`, `1:00:00`).

A timer widget is read back with `agent-view widget get <messageId>`, whose `definition` has upper-case `type` and `tone` (01, `references/widgets-and-buttons.md`); the script compares both case-insensitively. A definition is a timer widget when its title starts with `Timer: ` and it has a badge with `id` `state`. Its state is `done` for the badge label `Done`, `cancelled` for `Cancelled`, and `running` when it has a button with `id` `cancel` whose value is `<start>/<end>` with two times `Date.parse` accepts. Anything else: stderr `timer.sh: message <messageId> has no timer widget`, exit 1.

Subcommands:

1. `start`: `start` is now, `end` is now plus the duration. It runs `agent-view widget post - --reply <messageId> --body "Timer: <label>"` with the running widget on stdin, takes `messageId` from its output, then runs `agent-view pin <timer messageId>`. Prints `{"messageId":"<timer messageId>","label":"<label>","state":"running","start":"<start>","end":"<end>","remainingSeconds":<n>}`.
2. `tick`: `agent-view widget get <messageId>`. Running and `end` after now: `agent-view widget set <messageId> -` with the running widget, state `running`. Running and `end` at or before now: `agent-view widget set <messageId> -` with the done widget, then `agent-view pin <messageId> --remove`, state `finished`, `remainingSeconds` 0. Already `done` or `cancelled`: no further call, that state.
3. `cancel`: `agent-view widget get <messageId>`. Running: `agent-view widget set <messageId> -` with the cancelled widget, then `agent-view pin <messageId> --remove`, state `cancelled`. Already `done` or `cancelled`: no further call, that state.

`tick` and `cancel` print `{"messageId":"<messageId>","label":"<label>","state":"<state>","start":<start>,"end":<end>,"remainingSeconds":<n>}`, where `label` is the title after `Timer: `, `start` and `end` are the strings of the button value, and `remainingSeconds` is `max(0, ceil((end - now) / 1 s))`. For a widget that was already `done` or `cancelled` before the call, `start`, `end` and `remainingSeconds` are `null`.

### reminders.sh

Creates reminders and runs the reminder tick. A reminder is a canvas of the kitchen channel titled `Reminder: <name>` whose frontmatter holds its state (03, Reminders).

Usage: `sh scripts/reminders.sh [--channel <name>] add <name> <schedule> <action> <prompt> [--now <time>]` and `sh scripts/reminders.sh [--channel <name>] tick [--now <time>]`. `--channel` is passed to the channel-bound calls (`canvas list`, `canvas create`) as the global option `--channel <name>` before the subcommand; without it the CLI selects the channel itself (01, `references/channels-and-access.md`). Usage line for errors: `reminders.sh [--channel <name>] add <name> <schedule> <action> <prompt> | tick [--now <time>]`.

Values:

| Value | Rule | Error (stderr, exit 2) |
| --- | --- | --- |
| `<name>` | 1 to 60 characters, one line | `reminders.sh: name must be 1 to 60 characters on one line` |
| `<schedule>` | `daily HH:MM` (`HH` 00 to 23, `MM` 00 to 59) or `once YYYY-MM-DDTHH:MM` with a real calendar date | `reminders.sh: schedule must be daily HH:MM or once YYYY-MM-DDTHH:MM, got '<schedule>'` |
| `<action>` | `questionnaire` or `notify` | `reminders.sh: action must be questionnaire or notify, got '<action>'` |
| `<prompt>` | 1 to 200 characters, one line | `reminders.sh: prompt must be 1 to 200 characters on one line` |

Next time: for `daily HH:MM` the first local `HH:MM` strictly after now (today or tomorrow, by calendar day, so a daylight saving change keeps the wall clock time); for `once T` it is `T`. Written as local `YYYY-MM-DDTHH:MM`.

The reminder canvas body, exactly (values in double quotes with `\` and `"` escaped as `\\` and `\"`):

```markdown
---
schedule: "daily 17:00"
enabled: true
next: "2026-12-10T17:00"
action: questionnaire
prompt: "What does tonight look like?"
---

A kitchen reminder. Edit `enabled`, `schedule` or `next` above to pause or move it, and delete this canvas to delete it. `schedule` is `daily HH:MM` or `once YYYY-MM-DDTHH:MM`, times are local to the machine the agent runs on. When you change `schedule`, also set `next` to the next time it should fire. Nothing fires while no agent session runs.
```

Reading a reminder canvas: the frontmatter is the lines between a first line `---` and the next line that is `---` or `...`. Every line `<key>: <value>` with a key of `A-Za-z`, `0-9`, `_` and `-` starting with a letter counts; other lines are ignored. A value is trimmed; a value in double quotes is unquoted with `\"` and `\\` unescaped, a value in single quotes with `''` read as `'`. `enabled` absent counts as `true`. Problems, each one entry in `errors`: `no frontmatter`, `schedule must be daily HH:MM or once YYYY-MM-DDTHH:MM`, `next must be YYYY-MM-DDTHH:MM`, `action must be questionnaire or notify`, `prompt is missing`, `enabled must be true or false`.

Subcommands:

1. `add`: for a `once` schedule whose time is not after now, stderr `reminders.sh: once time <T> is not in the future`, exit 2. Otherwise `agent-view [--channel <name>] canvas create --title "Reminder: <name>" --body -` with the body above on stdin. Prints `{"id":"<canvas id>","number":<n>,"title":"Reminder: <name>","schedule":"<schedule>","enabled":true,"next":"<next>","action":"<action>","prompt":"<prompt>"}`.
2. `tick`: `agent-view [--channel <name>] canvas list`, then for every canvas whose title starts with `Reminder: `, in list order, `agent-view canvas get <id>`:
   - A canvas with a problem goes to `errors` and is not changed.
   - `enabled: false`: nothing happens, it does not count for `nextInSeconds`.
   - `next` after now: nothing happens, it counts for `nextInSeconds`.
   - `next` at or before now: the entry is `due` when now is at most 60 minutes after `next`, otherwise `skipped`. Either way the script writes the new state back before it reports the entry: for `daily` the `next:` line becomes the next time after now, for `once` the `enabled:` line becomes `enabled: false` (added as the last line of the frontmatter when absent). Every other byte of the body stays as it was. The write is `agent-view canvas update <id> --body - --base-version <version>` with the `version` of the `canvas get`.
   - On exit 6 of the update (`CONFLICT`) it runs `canvas get` again and decides again from the fresh body, at most 3 updates per canvas; after the third conflict the entry goes to `errors` with `conflict after 3 attempts`. Any other failure of `canvas get` or `canvas update` puts the entry into `errors` with `agent-view <subcommand> failed with exit <rc>` and the tick continues.

   Prints `{"now":"<now local YYYY-MM-DDTHH:MM>","due":[...],"skipped":[...],"errors":[...],"nextInSeconds":<n|null>}`. Entries of `due` and `skipped` are `{"id","number","title","action","prompt","scheduled","next"}` with `scheduled` the `next` value that was due and `next` the new value (`null` for `once`). Entries of `errors` are `{"id","number","title","problem"}`. `nextInSeconds` is `max(0, ceil((earliest next - now) / 1 s))` over the enabled reminders after the write, `null` when there is none. A failing `canvas list` fails the tick (exit 1). Otherwise the exit code is 0, also with `errors`.

The script fires nothing. The agent fires `due` entries after the script wrote them back, so a reminder fires at most once even when the agent stops in between (03, Reminders).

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

Each `tests/<name>.test.sh` is POSIX `sh`, needs no network and no real agent-view server or token, writes only below `.cache/tests/<name>/` of the repository (removed and recreated at its start), and exits non-zero on the first failed assertion with a line `FAIL: <case>: <what>`. Stub commands (`agent-view`, `curl`, `wget`, `npm`, `node`) are small `sh` scripts written into a stub directory that is put first on `PATH`. Cases that need a command to be missing use `PATH=<stub dir>:/usr/bin:/bin`, with a symlink to the real `node` in the stub directory when the case needs `node`. `install.test.sh` and `doctor.test.sh` never put `/usr/bin` or `/bin` on `PATH`: their `PATH` is the stub directory and a tools directory of symlinks to exactly the system utilities the scripts need (for example `sh`, `awk`, `sed`, `grep`, `cat`, `head`, `mktemp`, `rm`, `dirname`, `env`), so a real `npm`, `curl`, `wget` or `agent-view` can never run, and a missing command is a stub left out.

| File | Cases |
| --- | --- |
| `validate-skills.test.sh` | the repository itself passes; a valid fixture skill passes; one fixture per problem of the validate-skills table fails with exit 1 and its exact problem line (missing `SKILL.md`, file in `skills/`, no opening fence, no closing fence, no name, name with upper case, name with `--`, name 65 characters, name not equal to the directory, no description, description of 1025 characters, `SKILL.md` of 500 lines, invalid JSON, dead link, absolute link); a link inside a fenced code block, inside an inline code span, an `https://` link, a `#fragment` link and a link with a fragment to an existing file are not problems; a 1024 character description and a 499 line `SKILL.md` pass |
| `check-templates.test.sh` | without `agent-view` on `PATH` it prints the skipped line and exits 0; with a stub that exits 1 every template passes and the stub received the exact arguments above; with a stub that exits 2 for one file that file is reported with the stub's stderr and the script exits 1 |
| `install.test.sh` | an installed stub CLI: the already-installed line, exit 0 and no download or npm call, with and without `AGENT_VIEW_URL`; with `AGENT_VIEW_URL`: `--update` downloads anyway; a URL without scheme exits 2 with its message; a URL with a trailing `/` downloads `<url>/cli/install.sh` without a double slash; a failing `curl` stub exits 1 with the download message; a failing installer exits 1 with its message. Without `AGENT_VIEW_URL` (stub `npm` recording its arguments, answering `prefix -g` with a stub prefix): it runs exactly `npm install -g @agent-view/cli@latest` and prints the installed line; `--update` with an installed CLI runs npm anyway; without `npm` on `PATH` it exits 1 with its message and calls nothing; a failing `npm install` exits 1 with its message; the `PATH` hint line appears only when `<prefix>/bin` is not on `PATH`. An unknown argument exits 2; with `AGENT_VIEW_TOKEN=avt_secret_test` the string never appears in stdout or stderr of any case |
| `timer.test.sh` | `TZ=UTC`, stub `agent-view` recording its arguments and stdin; `start <id> Pasta 9 --now 2026-12-10T18:00:00Z` calls `widget post - --reply <id> --body Timer: Pasta` with a widget JSON-equal to `skills/av-kitchen-brain/assets/widgets/timer.json`, then `pin <timer id>`, and prints the start line; the durations `9m`, `90s` and `1m30s` give their end times; a bad duration, an empty and a 41 character label and an unknown subcommand exit 2 with their messages and no `agent-view` call; `tick` half way prints `running` and sets progress 50 and the remaining time; `tick` after the end sets the done widget, unpins and prints `finished`; `tick` on a done widget and `cancel` on a cancelled one call only `widget get`; `cancel` on a running timer sets the cancelled widget and unpins; a definition with upper-case `type` and `tone` from the stub is read; a widget without a timer exits 1 with its message; a failing `widget get` exits 1 with the stub's stderr and the failure line; without `node` it exits 2; every printed line parses with `JSON.parse` |
| `reminders.test.sh` | `TZ=UTC`, stub `agent-view` recording its arguments and stdin and answering `canvas list`, `get`, `create` and `update` from fixture files; `add` of `daily 17:00` before and after 17:00 gives today and tomorrow; `add` of a future `once` creates the exact body of 02; a past `once`, a bad schedule, a bad action, a 61 character name and a 201 character prompt exit 2 without an `agent-view` call; a prompt with `"` and `\` round-trips through `add` and `tick`; `--channel kitchen` reaches `canvas list` and `canvas create` as the global option; `tick` with a due `daily` entry updates only the `next:` line with `--base-version`, reports it in `due` and the new `next`; a due `once` entry gets `enabled: false` and `next` `null`; an entry 61 minutes late is `skipped` and advanced; a future entry and a disabled entry cause no update, and `nextInSeconds` is the time to the earliest enabled one; canvases without the `Reminder: ` prefix are never read; a canvas without frontmatter or with a bad `next` is in `errors` while the others are handled; one `CONFLICT` (exit 6) is retried after a fresh `get`, three conflicts give `conflict after 3 attempts`; a failing `canvas list` exits 1; every printed line parses with `JSON.parse` |
| `doctor.test.sh` | stubs for `agent-view` (answering `--version`, `serve` and `whoami` from per-case fixtures and recording its calls), `npm` (an `install` that writes an npm `agent-view` stub into the stub prefix `bin`, `prefix -g`) and `curl` (serving a stub installer that writes a curl `agent-view` stub into `AGENT_VIEW_INSTALL_DIR`), `TMPDIR` and `HOME` below the case directory. Remote: all good: `ok` true, `mode` `remote`, exit 0, every key in order, `instance` `null`, `actions` `[]`; a missing CLI is installed through `install.sh` from `<url>/cli/install.sh` with the action `CLI_INSTALLED`; `URL_INVALID`, `TOKEN_MISSING` (no `whoami` call), `CLI_INSTALL_FAILED` and `CLI_NOT_ON_PATH` with their fixes; `serve` is never called. Local: a running npm CLI: `serve` once without arguments, `whoami` without `AGENT_VIEW_URL` and `AGENT_VIEW_TOKEN` in its environment, `url` and `instance` from the instance info, `INSTANCE_STARTED` only for `started` true; no CLI: `npm install -g @agent-view/cli@latest`, then `serve`, actions `NPM_CLI_INSTALLED` and `INSTANCE_STARTED`; a curl CLI whose `serve` exits 2 with the no-server message: npm install, the curl file removed with `CURL_CLI_REMOVED`, `serve` again with the npm CLI, `ok` true; the same with the curl CLI as a symlink: not removed, `CLI_NO_SERVER`; `NPM_MISSING`, `NPM_INSTALL_FAILED`, `CLI_NOT_ON_PATH`, `SERVE_FAILED` (exit 1 with an `error.code` and message in the message, and exit 0 with output that is not JSON), `TOKEN_WITHOUT_URL` (no install, no `serve`) with their fixes; a `serve` warning lands in `warnings`; `ownerUrl` and `config` `null` in the instance info give `null` in `instance`. Both modes: each other problem code of the doctor table with its scenario and exit 1 (`NODE_MISSING` and `NODE_TOO_OLD` through stubs of `node`, `CLI_MISSING` without the CLI after `NODE_MISSING`), the local and remote fixes of `TOKEN_REJECTED` and `SERVER_UNREACHABLE`; `WHOAMI_FAILED` names the CLI's `error.code`; steps 7 to 9 skipped after a failed `whoami`; the version warning lands in `warnings`; a channel with a leading `#` in `AGENT_VIEW_CHANNEL` and in `--require` is matched without it; both usage errors exit 2 without JSON and without any stub call; every printed document parses with `JSON.parse`; the stub `serve` prints the token `avt_secret_test` in its instance info and `AGENT_VIEW_TOKEN=avt_secret_test` is used in the remote cases, and the string never appears in stdout, stderr or any file below the case directory outside the stub fixtures |
