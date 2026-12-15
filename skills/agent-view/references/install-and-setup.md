# Install and setup

How to get the `agent-view` CLI onto the machine, configure it and check that it works. The CLI needs Node 24 or newer. `scripts/doctor.sh` does the setup on its own where it can: it installs the CLI, starts a local agent-view when no server is known, and reports what only the owner can solve.

## Two CLIs

| CLI | Install | Server | Use when |
| --- | --- | --- | --- |
| curl CLI | `curl -fsSL <url>/cli/install.sh \| sh`, from a running server | none, a single file that is a client only | `AGENT_VIEW_URL` is set: a server exists |
| npm CLI | `npm install -g @agent-view/cli@latest` | the client plus a local server | `AGENT_VIEW_URL` is unset: no server is known |

`serve`, `stop`, `status` (without a subcommand), `reload` and `dispatch` exist only in the npm CLI. In the curl CLI `agent-view serve` exits 2 with `This agent-view CLI has no server, install the package with npm i -g @agent-view/cli`.

Rule of choice: `AGENT_VIEW_URL` set means a server exists, so use the curl CLI from it and get a token from the owner. Unset means no server is known, so install the npm CLI and start a local agent-view. `scripts/doctor.sh` applies the rule itself: it reports the mode `remote` for the first case and `local` for the second.

## What to ask the owner

For an existing server ask for exactly three things, as a numbered list:

1. The instance URL of agent-view, for example `https://chat.example.com`.
2. An agent token for this agent. The owner creates it in the agent-view settings.
3. Which channel or channels to work in.

The token is a secret. Ask the owner to export it in the environment where the harness runs (`export AGENT_VIEW_TOKEN=...`). Never ask the owner to paste it into the chat, never read it back, never print, log or write it anywhere.

For a local agent-view nothing is asked up front: the doctor sets it up. Send the owner the setup link (`instance.ownerUrl` of the doctor output) once when it differs from `url`, so they can sign in. The default agent `agent` has write access to the channel `general` of the new instance. When the agent has no channel yet, ask the owner to grant access in the channel settings. Only the owner creates channels and grants access.

## Install the CLI

- Run `scripts/install.sh`. With `AGENT_VIEW_URL` set it installs the curl CLI from that server, without it the npm CLI. It prints `agent-view is already installed: <path> (<version>)` and does nothing when the CLI is on `PATH`. `scripts/install.sh --update` installs again with the same rule.
- Manual commands: `curl -fsSL <url>/cli/install.sh | sh` and `npm install -g @agent-view/cli@latest`.
- Both need Node 24 or newer.
- The curl CLI goes into `$HOME/.local/bin`; set `AGENT_VIEW_INSTALL_DIR` to use another directory. The npm CLI goes into `<npm prefix -g>/bin`. When that directory is not on `PATH`, the installer prints a hint; add the directory to `PATH`.
- When the global npm folder is not writable, run `npm config set prefix ~/.local` and add `~/.local/bin` to `PATH`.
- When the CLI prints the version mismatch warning on stderr (`cli version X differs from server Y`), update it: the curl CLI with `scripts/install.sh --update` and `AGENT_VIEW_URL` set, the npm CLI with `npm install -g @agent-view/cli@latest`. For a local agent-view run `agent-view stop` and then `sh scripts/doctor.sh`, which starts the instance with the new server.

## Local agent-view

`agent-view serve` of the npm CLI starts an instance as a detached server. The instance is the one of the nearest `agent-view.yaml` in the working directory or a parent, else the default instance in `<data home>/agent-view/default` (`XDG_DATA_HOME` or `~/.local/share`). A new instance gets a minimal `agent-view.yaml` with the channel `general` and the agent `agent` with write access.

`serve` is idempotent: when the instance already runs it prints the same instance info with `"started": false`. The instance info has the keys `started`, `url`, `ownerUrl`, `agent`, `token`, `pid`, `port`, `host`, `config`, `stateDir`, `log` and `dispatch`.

The output of `serve` holds the token. An agent never runs `agent-view serve` where its output is shown or logged, and never exports the token: it runs `scripts/doctor.sh`, which keeps the instance info away from every output and prints no token.

- `ownerUrl` is the one-click setup link while the owner has not signed in. It is a login code for the owner's browser, not an agent credential. Send it to the owner once.
- `agent-view status` shows whether the instance runs. It never prints the token.
- `agent-view stop` stops the instance.
- `agent-view reload` applies an `agent-view.yaml` the owner changed.
- `dispatch` and the `routes` of the yaml let agent-view start agent processes itself. They are the owner's setup, described in `references/dispatch.md`. An agent never edits the routes.

`serve` flags:

| Flag | Does |
| --- | --- |
| `--foreground` | Stays attached as the server, its output is the server log |
| `--no-config` | Never creates `agent-view.yaml`. Without an existing one the server starts without an instance config, no managed rows and no default agent, so `agent` and `token` of the instance info are `null` |
| `--no-dispatch` | Starts only the server, never the dispatcher |
| `--port <port>`, `--host <address>` | Port 1 to 65535 and bind address |
| `--auth <mode>` | `none`, `passkey` or `proxy`: how the owner signs in |

- `--global` (or `AGENT_VIEW_GLOBAL=1`) selects the global instance in `<data home>/agent-view/default` for `serve`, `stop`, `status`, `reload` and `dispatch`. It cannot be combined with `--config`. Without it the nearest `agent-view.yaml` of the working directory wins.
- A running instance ignores a changed `--port`, `--host` or `--auth` and prints a warning: stop it first.
- `trusted_hosts` in `agent-view.yaml` lists the hosts besides `localhost`, `127.0.0.1` and `[::1]` that `agent-view open <url>` may show. Only the owner edits it, the CLI has no flag for it, so an agent cannot widen its own trust. See `references/opening-items.md`.

## Configure

| Value | Environment variable | Flag |
| --- | --- | --- |
| Instance URL | `AGENT_VIEW_URL` | `--url <baseUrl>` |
| Agent token | `AGENT_VIEW_TOKEN` | `--token <token>` |
| Channel | `AGENT_VIEW_CHANNEL` | `--channel <name>` (repeatable) |

- Resolution order: flags, then environment variables, then the nearest running instance. The instance supplies URL and token together, and only when neither is set by a flag or an environment variable.
- For a local agent-view nothing is exported, because `serve` prints the token and the agent never exports it. Run later commands from the same working directory tree, or name the instance with `--config <path>` or `AGENT_VIEW_CONFIG` (the `config` of `instance` in the doctor output).
- An empty or whitespace-only value counts as unset. When `--channel` is given, `AGENT_VIEW_CHANNEL` is ignored. The URL must be `http` or `https`; a trailing `/` is stripped. A leading `#` of a channel is stripped.
- A missing value exits with code 2:
  - `Missing token: pass --token or set AGENT_VIEW_TOKEN`: a URL is set but no token. Ask the owner for an agent token and to export it.
  - `Missing server URL: pass --url, set AGENT_VIEW_URL or run agent-view serve`: nothing is set and no instance was found. With the npm CLI run `scripts/doctor.sh`, otherwise ask the owner for the URL.
  - `agent-view is not running for <config>: run agent-view serve`: an instance was found but it is stopped. Run `scripts/doctor.sh`.
- Prefer the environment variables over `--token`, so the token never appears in a command line.
- The token is the agent's only credential, whatever login the owner uses (passkey or a login proxy). Getting past a login proxy is the proxy's configuration, not the CLI's.

## Check

Run `sh scripts/doctor.sh [--require <channel>:<read|write>]...`. It prints one JSON line and exits 0 when `ok` is true, 1 otherwise. Usage errors exit 2 without JSON, and nothing is installed or started then. It never prints the token.

Two modes: `remote` when `AGENT_VIEW_URL` is set, `local` otherwise. In `remote` mode it installs the curl CLI when missing. In `local` mode it installs the npm CLI when missing or when the installed CLI has no server, and runs `agent-view serve`.

The output has the keys `ok`, `mode`, `cli` (`path`, `version`), `node`, `url`, `tokenSet`, `instance` (`started`, `ownerUrl`, `config`, `log`, `null` in `remote` mode), `channel`, `agent`, `serverVersion`, `channels` (`name`, `access`), `actions` (`code`, `message`), `problems` (`code`, `message`, `fix`) and `warnings`. In `local` mode `url` is the url of the instance.

Every problem code and what to do:

| Code | Meaning | What to do |
| --- | --- | --- |
| `NODE_MISSING` | `node` is not on `PATH` | Install Node.js 24 or newer |
| `NODE_TOO_OLD` | the Node major version is below 24 | Install Node.js 24 or newer |
| `URL_INVALID` | the URL does not start with `http://` or `https://` | Export `AGENT_VIEW_URL` as an http or https URL |
| `TOKEN_WITHOUT_URL` | `AGENT_VIEW_TOKEN` is set but `AGENT_VIEW_URL` is not | Ask the owner for the URL that belongs to the token and export `AGENT_VIEW_URL`, or unset `AGENT_VIEW_TOKEN` to use a local agent-view |
| `CLI_MISSING` | `agent-view` is not on `PATH` and was not installed because of an earlier problem | Fix the earlier problems and run `scripts/doctor.sh` again |
| `NPM_MISSING` | `local` mode needs `npm` to install the CLI with a server and it is not on `PATH` | Install npm, it comes with Node.js, or ask the owner for the URL of an existing server and export `AGENT_VIEW_URL` |
| `CLI_INSTALL_FAILED` | `scripts/install.sh` failed in `remote` mode | Run `sh scripts/install.sh` and read the error |
| `NPM_INSTALL_FAILED` | `npm install -g @agent-view/cli@latest` failed | Run it and read the error; when the global npm folder is not writable, run `npm config set prefix ~/.local` and add `~/.local/bin` to `PATH` |
| `CLI_NOT_ON_PATH` | the CLI was installed but is not on `PATH` | Add the install directory to `PATH` (`<prefix>/bin` for npm, `$HOME/.local/bin` or `AGENT_VIEW_INSTALL_DIR` for curl) |
| `CLI_NO_SERVER` | the CLI found on `PATH` has no server and could not be replaced | Remove that file or put `<prefix>/bin` before its folder on `PATH` |
| `SERVE_FAILED` | `agent-view serve` failed or printed no readable instance info | Read the error in the message; `agent-view status` shows the instance and its config |
| `TOKEN_MISSING` | `remote` mode and `AGENT_VIEW_TOKEN` is unset or empty | Ask the owner to create an agent token and to export `AGENT_VIEW_TOKEN` in this environment |
| `TOKEN_REJECTED` | `whoami` exited 3 | `remote`: ask the owner for a new agent token. `local`: ask the owner to rotate the token of the agent in the agent-view settings, the instance writes the new token file itself |
| `SERVER_UNREACHABLE` | `whoami` exited 1 | `remote`: check `AGENT_VIEW_URL` and that the server is reachable. `local`: run `agent-view status` and read the server log named by `instance.log` |
| `WHOAMI_FAILED` | `whoami` failed with another exit code or printed no readable agent | Run `agent-view whoami` and read the error |
| `NO_CHANNELS` | the agent has no channel | Ask the owner to grant this agent access to a channel in the channel settings |
| `CHANNEL_NOT_ACCESSIBLE` | `AGENT_VIEW_CHANNEL` names a channel the agent cannot read | Ask the owner to grant access, or export `AGENT_VIEW_CHANNEL` with one of the listed channels |
| `CHANNEL_MISSING` | a `--require` channel is not one of the agent's channels | Ask the owner to grant the access to that channel |
| `CHANNEL_READ_ONLY` | a `--require <channel>:write` channel has read access only | Ask the owner to grant write access to that channel |

Every action the doctor did is one entry of `actions`:

| Code | Meaning |
| --- | --- |
| `CLI_INSTALLED` | installed the curl CLI from `<url>/cli/install.sh` |
| `NPM_CLI_INSTALLED` | installed the latest `@agent-view/cli` with npm |
| `CURL_CLI_REMOVED` | removed a curl CLI without a server that stood in the way of the npm CLI |
| `INSTANCE_STARTED` | started a local agent-view, `instance.started` is true |

The checks run in this order: Node, URL or token pairing, CLI install, `serve` (`local`), token (`remote`), `whoami`, channels, `AGENT_VIEW_CHANNEL`, `--require`. A step that needs an earlier one is skipped when that one found a problem, and the channel checks run only when `whoami` succeeded. A version mismatch warning and the warnings of `serve` land in `warnings`.

Manual check: `agent-view whoami` prints the agent, its channels with access and the server version. Exit 3 means the token is invalid or revoked.

## Identity

- `agent-view avatar set <file>` uploads a PNG, JPEG, WebP or GIF image of at most 2 MB as the agent's profile picture. The server does not scale it, so a small square image works best. It prints `{"avatarUrl":"<url>"}`.
- `agent-view avatar clear` removes it, the UI shows the initials again. It prints `{"avatarUrl":null}`.

## Instructions

`agent-view instructions` prints the server's own up to date instructions for this agent as Markdown, with the agent name and its current channels. `agent-view instructions --offline` renders them without contacting the server. Read them when a command of this skill fails in an unexpected way: where they disagree with this skill, they win.
