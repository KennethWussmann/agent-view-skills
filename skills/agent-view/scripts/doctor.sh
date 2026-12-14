#!/bin/sh
set -eu

usage="doctor.sh [--require <channel>:<read|write>]..."
requires=""
nl='
'
tab=$(printf '\t')

while [ $# -gt 0 ]; do
  case "$1" in
    --require)
      value=""
      if [ $# -ge 2 ]; then
        value=$2
      fi
      access=${value##*:}
      name=${value%:*}
      name=${name#\#}
      case "$value" in
        *:*) ;;
        *) name="" ;;
      esac
      case "$name" in
        *:*) name="" ;;
      esac
      case "$access" in
        read | write) ;;
        *) name="" ;;
      esac
      if [ -z "$name" ]; then
        echo "doctor.sh: --require takes <channel>:read or <channel>:write, got '$value'" >&2
        exit 2
      fi
      requires="$requires$name$tab$access$nl"
      shift 2
      ;;
    *)
      echo "doctor.sh: unknown argument '$1', usage: $usage" >&2
      exit 2
      ;;
  esac
done

esc() {
  printf '%s' "$1" | awk '
    BEGIN {
      ORS = ""
      for (i = 1; i < 32; i++) m[sprintf("%c", i)] = sprintf("\\u%04x", i)
      m[sprintf("%c", 8)] = "\\b"
      m[sprintf("%c", 9)] = "\\t"
      m[sprintf("%c", 12)] = "\\f"
      m[sprintf("%c", 13)] = "\\r"
    }
    {
      if (NR > 1) printf "\\n"
      s = $0
      n = length(s)
      out = ""
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (c == "\\") out = out "\\\\"
        else if (c == "\"") out = out "\\\""
        else if (c in m) out = out m[c]
        else out = out c
      }
      printf "%s", out
    }'
}

jstr() {
  if [ -z "$1" ]; then
    printf 'null'
  else
    printf '"%s"' "$(esc "$1")"
  fi
}

here=$(cd "$(dirname "$0")" && pwd)

if [ -n "${AGENT_VIEW_URL:-}" ]; then
  mode=remote
else
  mode=local
fi

errfile=$(mktemp)
trap 'rm -f "$errfile" "$errfile.req"' EXIT

problems=""
actions=""
warnings=""

problem() {
  item=$(printf '{"code":"%s","message":"%s","fix":"%s"}' "$1" "$(esc "$2")" "$(esc "$3")")
  if [ -n "$problems" ]; then
    problems="$problems,"
  fi
  problems="$problems$item"
}

action() {
  item=$(printf '{"code":"%s","message":"%s"}' "$1" "$(esc "$2")")
  if [ -n "$actions" ]; then
    actions="$actions,"
  fi
  actions="$actions$item"
}

add_warnings() {
  found=$(node -e '
    const lines = require("fs").readFileSync(process.argv[1], "utf8").split("\n");
    const found = [];
    for (const line of lines) {
      try {
        const d = JSON.parse(line);
        if (d && typeof d.warning === "string") found.push(JSON.stringify(d.warning));
      } catch (e) {}
    }
    process.stdout.write(found.join(","));
  ' "$errfile" 2>/dev/null || true)
  if [ -n "$found" ]; then
    if [ -n "$warnings" ]; then
      warnings="$warnings,"
    fi
    warnings="$warnings$found"
  fi
}

read_error() {
  err_code=""
  err_message=""
  parsed_error=$(node -e '
    const lines = require("fs").readFileSync(process.argv[1], "utf8").split("\n");
    let code = "";
    let message = "";
    for (const line of lines) {
      try {
        const d = JSON.parse(line);
        if (d && d.error) {
          if (typeof d.error.code === "string") code = d.error.code;
          if (typeof d.error.message === "string") message = d.error.message;
        }
      } catch (e) {}
    }
    const clean = (s) => s.replace(/[\t\r\n]/g, " ");
    process.stdout.write(clean(code) + "\n" + clean(message) + "\n");
  ' "$errfile" 2>/dev/null || true)
  err_code=$(printf '%s\n' "$parsed_error" | sed -n 1p)
  err_message=$(printf '%s\n' "$parsed_error" | sed -n 2p)
}

node_version=""
cli_path=""
cli_version=""
agent=""
server_version=""
channels=""
node_ok=0
npm_installed=0
url=""
token_set=false
instance_json=null
instance_log=""

if command -v node >/dev/null 2>&1; then
  node_version=$(node --version 2>/dev/null || true)
  major=${node_version#v}
  major=${major%%.*}
  case "$major" in
    '' | *[!0-9]*) major=0 ;;
  esac
  if [ "$major" -ge 24 ]; then
    node_ok=1
  else
    problem NODE_TOO_OLD "Node.js ${node_version:-of unknown version} is older than 24." "Install Node.js 24 or newer"
  fi
else
  problem NODE_MISSING "Node.js is not on PATH." "Install Node.js 24 or newer"
fi

if [ "$mode" = remote ]; then
  url=${AGENT_VIEW_URL}
  while [ "${url%/}" != "$url" ]; do
    url=${url%/}
  done
  case "$url" in
    http://* | https://*) ;;
    *) problem URL_INVALID "AGENT_VIEW_URL '$url' does not start with http:// or https://." "Export AGENT_VIEW_URL as an http or https URL" ;;
  esac
elif [ -n "${AGENT_VIEW_TOKEN:-}" ]; then
  problem TOKEN_WITHOUT_URL "AGENT_VIEW_TOKEN is set but AGENT_VIEW_URL is not." "Ask the owner for the agent-view URL that belongs to the token and export AGENT_VIEW_URL, or unset AGENT_VIEW_TOKEN to use a local agent-view"
fi

if [ -n "${AGENT_VIEW_TOKEN:-}" ]; then
  token_set=true
fi

resolve_cli() {
  hash -r 2>/dev/null || true
  cli_path=$(command -v agent-view 2>/dev/null) || cli_path=""
  cli_version=""
  if [ -n "$cli_path" ]; then
    cli_version=$(agent-view --version 2>/dev/null | head -n 1 || true)
  fi
}

npm_prefix() {
  npm prefix -g 2>/dev/null || true
}

run_install() {
  install_rc=0
  sh "$here/install.sh" "$@" >&2 || install_rc=$?
}

npm_missing() {
  problem NPM_MISSING "npm is not on PATH, it installs the agent-view CLI with a server." "Install npm, it comes with Node.js, or ask the owner for the URL of an existing agent-view server and export AGENT_VIEW_URL"
}

npm_install_failed() {
  problem NPM_INSTALL_FAILED "npm install -g @agent-view/cli@latest failed (install.sh exit code $1)." "Run npm install -g @agent-view/cli@latest and read the error. When the global npm folder is not writable, run npm config set prefix ~/.local and add ~/.local/bin to PATH"
}

not_on_path_npm() {
  problem CLI_NOT_ON_PATH "The agent-view CLI was installed with npm but is not on PATH." "Add $(npm_prefix)/bin to PATH"
}

resolve_cli
if [ -z "$cli_path" ]; then
  if [ -n "$problems" ]; then
    problem CLI_MISSING "The agent-view CLI is not on PATH and was not installed because of the problems above." "Fix the problems above and run scripts/doctor.sh again"
  elif [ "$mode" = remote ]; then
    run_install
    if [ "$install_rc" -ne 0 ]; then
      problem CLI_INSTALL_FAILED "scripts/install.sh failed with exit code $install_rc." "Run sh scripts/install.sh and read the error"
    else
      action CLI_INSTALLED "Installed the agent-view CLI from $url/cli/install.sh."
      resolve_cli
      if [ -z "$cli_path" ]; then
        install_dir=${AGENT_VIEW_INSTALL_DIR:-}
        if [ -z "$install_dir" ]; then
          install_dir=${HOME:-}/.local/bin
        fi
        problem CLI_NOT_ON_PATH "The agent-view CLI was installed but is not on PATH." "Add $install_dir to PATH"
      fi
    fi
  elif ! command -v npm >/dev/null 2>&1; then
    npm_missing
  else
    run_install
    if [ "$install_rc" -ne 0 ]; then
      npm_install_failed "$install_rc"
    else
      npm_installed=1
      action NPM_CLI_INSTALLED "Installed the latest @agent-view/cli with npm."
      resolve_cli
      if [ -z "$cli_path" ]; then
        not_on_path_npm
      fi
    fi
  fi
fi

serve_result=""

serve_attempt() {
  serve_result=done
  serve_rc=0
  serve_out=$(agent-view serve 2>"$errfile") || serve_rc=$?
  add_warnings
  read_error
  if [ "$serve_rc" -eq 0 ]; then
    info=$(printf '%s' "$serve_out" | node -e '
      let d;
      try {
        d = JSON.parse(require("fs").readFileSync(0, "utf8"));
      } catch (e) {
        process.exit(1);
      }
      if (!d || typeof d.url !== "string" || d.url === "") process.exit(1);
      const s = (v) => (typeof v === "string" ? v.replace(/[\t\r\n]/g, " ") : "");
      process.stdout.write([d.started === true ? "true" : "false", s(d.url), s(d.ownerUrl), s(d.config), s(d.log)].join("\n") + "\n");
    ' 2>/dev/null) || info=""
    serve_out=""
    if [ -z "$info" ]; then
      problem SERVE_FAILED "agent-view serve exited 0 but printed no readable instance info." "Read the error in the message, agent-view status shows the instance and its config"
      return 0
    fi
    started=$(printf '%s\n' "$info" | sed -n 1p)
    url=$(printf '%s\n' "$info" | sed -n 2p)
    owner_url=$(printf '%s\n' "$info" | sed -n 3p)
    instance_config=$(printf '%s\n' "$info" | sed -n 4p)
    instance_log=$(printf '%s\n' "$info" | sed -n 5p)
    instance_json=$(printf '{"started":%s,"ownerUrl":%s,"config":%s,"log":%s}' "$started" "$(jstr "$owner_url")" "$(jstr "$instance_config")" "$(jstr "$instance_log")")
    if [ "$started" = true ]; then
      action INSTANCE_STARTED "Started a local agent-view at $url."
    fi
    return 0
  fi
  serve_out=""
  if [ "$serve_rc" -eq 2 ] && grep -F "This agent-view CLI has no server" "$errfile" >/dev/null 2>&1; then
    serve_result=nosrv
    return 0
  fi
  message="agent-view serve failed with exit code $serve_rc"
  if [ -n "$err_code" ]; then
    message="$message, error code $err_code"
  fi
  if [ -n "$err_message" ]; then
    message="$message: $err_message"
  fi
  problem SERVE_FAILED "$message." "Read the error in the message, agent-view status shows the instance and its config"
}

recover_no_server() {
  serve_result=done
  old_path=$cli_path
  if [ "$npm_installed" -eq 0 ]; then
    if ! command -v npm >/dev/null 2>&1; then
      npm_missing
      return 0
    fi
    run_install --update
    if [ "$install_rc" -ne 0 ]; then
      npm_install_failed "$install_rc"
      return 0
    fi
    npm_installed=1
    action NPM_CLI_INSTALLED "Installed the latest @agent-view/cli with npm."
  fi
  resolve_cli
  if [ -z "$cli_path" ]; then
    not_on_path_npm
    return 0
  fi
  if [ "$cli_path" = "$old_path" ] && [ -f "$cli_path" ] && [ ! -L "$cli_path" ]; then
    rm -f "$cli_path"
    action CURL_CLI_REMOVED "Removed $old_path, an agent-view CLI without a server."
    resolve_cli
    if [ -z "$cli_path" ]; then
      not_on_path_npm
      return 0
    fi
  fi
  serve_result=again
}

if [ "$mode" = local ] && [ -z "$problems" ]; then
  serve_attempt
  if [ "$serve_result" = nosrv ]; then
    recover_no_server
    if [ "$serve_result" = again ]; then
      serve_attempt
      if [ "$serve_result" = nosrv ]; then
        problem CLI_NO_SERVER "The agent-view CLI at $cli_path has no server." "Remove $cli_path or put $(npm_prefix)/bin before its folder on PATH"
      fi
    fi
  fi
fi

if [ "$mode" = remote ] && [ "$token_set" = false ]; then
  problem TOKEN_MISSING "AGENT_VIEW_TOKEN is not set." "Ask the owner to create an agent token and to export AGENT_VIEW_TOKEN in this environment"
fi

channel=${AGENT_VIEW_CHANNEL:-}
channel=${channel#\#}

whoami_ran=0
if [ -z "$problems" ]; then
  rc=0
  out=$(agent-view whoami 2>"$errfile") || rc=$?
  add_warnings
  if [ "$rc" -eq 0 ]; then
    parsed=$(printf '%s' "$out" | node -e '
      let d;
      try {
        d = JSON.parse(require("fs").readFileSync(0, "utf8"));
      } catch (e) {
        process.exit(1);
      }
      if (!d || !d.agent || typeof d.agent.name !== "string" || !Array.isArray(d.channels)) process.exit(1);
      const clean = (s) => String(s).replace(/[\t\r\n]/g, " ");
      const lines = [clean(d.agent.name), typeof d.serverVersion === "string" ? clean(d.serverVersion) : ""];
      for (const c of d.channels) {
        if (!c || typeof c.name !== "string") process.exit(1);
        lines.push(clean(c.access === "write" ? "write" : "read") + "\t" + clean(c.name));
      }
      process.stdout.write(lines.join("\n") + "\n");
    ' 2>/dev/null) || parsed=""
    if [ -n "$parsed" ]; then
      whoami_ran=1
      agent=$(printf '%s\n' "$parsed" | sed -n 1p)
      server_version=$(printf '%s\n' "$parsed" | sed -n 2p)
      channels=$(printf '%s\n' "$parsed" | sed '1,2d')
    else
      problem WHOAMI_FAILED "agent-view whoami exited 0 but printed no readable agent and channels." "Run agent-view whoami and read the error"
    fi
  else
    read_error
    code_text=""
    if [ -n "$err_code" ]; then
      code_text=", error code $err_code"
    fi
    case "$rc" in
      3)
        if [ "$mode" = remote ]; then
          fix="Ask the owner for a new agent token"
        else
          fix="Ask the owner to rotate the token of agent agent in the agent-view settings, the instance writes the new token file itself"
        fi
        problem TOKEN_REJECTED "The server rejected the token (exit code 3$code_text)." "$fix"
        ;;
      1)
        if [ "$mode" = remote ]; then
          fix="Check AGENT_VIEW_URL and that the server is reachable"
        elif [ -n "$instance_log" ]; then
          fix="Run agent-view status and read the server log $instance_log"
        else
          fix="Run agent-view status and read the server log"
        fi
        problem SERVER_UNREACHABLE "The server at $url is not reachable (exit code 1$code_text)." "$fix"
        ;;
      *)
        message="agent-view whoami failed with exit code $rc$code_text"
        if [ -n "$err_message" ]; then
          message="$message: $err_message"
        fi
        problem WHOAMI_FAILED "$message." "Run agent-view whoami and read the error"
        ;;
    esac
  fi
fi

access_of() {
  printf '%s\n' "$channels" | while IFS="$tab" read -r a n; do
    if [ "$n" = "$1" ] && [ -n "$a" ]; then
      printf '%s' "$a"
      break
    fi
  done
}

if [ "$whoami_ran" -eq 1 ]; then
  if [ -z "$channels" ]; then
    problem NO_CHANNELS "The agent $agent has no channels." "Ask the owner to grant this agent access to a channel in the channel settings"
  fi
  if [ -n "$channel" ] && [ -z "$(access_of "$channel")" ]; then
    problem CHANNEL_NOT_ACCESSIBLE "The channel $channel from AGENT_VIEW_CHANNEL is not accessible for agent $agent." "Ask the owner to grant access to $channel, or export AGENT_VIEW_CHANNEL with one of the listed channels"
  fi
  printf '%s' "$requires" | while IFS="$tab" read -r rname raccess; do
    [ -n "$rname" ] || continue
    have=$(access_of "$rname")
    if [ -z "$have" ]; then
      printf '%s\t%s\t%s\n' CHANNEL_MISSING "$rname" "$raccess"
    elif [ "$raccess" = write ] && [ "$have" != write ]; then
      printf '%s\t%s\t%s\n' CHANNEL_READ_ONLY "$rname" "$raccess"
    fi
  done > "$errfile.req"
  while IFS="$tab" read -r rcode rname raccess; do
    case "$rcode" in
      CHANNEL_MISSING) problem CHANNEL_MISSING "The channel $rname is not accessible for agent $agent." "Ask the owner to grant $raccess access to $rname" ;;
      CHANNEL_READ_ONLY) problem CHANNEL_READ_ONLY "The channel $rname is read only for agent $agent." "Ask the owner to grant write access to $rname" ;;
    esac
  done < "$errfile.req"
  rm -f "$errfile.req"
fi

channels_json=""
if [ -n "$channels" ]; then
  while IFS="$tab" read -r a n; do
    item=$(printf '{"name":"%s","access":"%s"}' "$(esc "$n")" "$(esc "$a")")
    if [ -n "$channels_json" ]; then
      channels_json="$channels_json,"
    fi
    channels_json="$channels_json$item"
  done <<EOT
$channels
EOT
fi

ok=false
if [ -z "$problems" ]; then
  ok=true
fi

printf '{"ok":%s,"mode":"%s","cli":{"path":%s,"version":%s},"node":%s,"url":%s,"tokenSet":%s,"instance":%s,"channel":%s,"agent":%s,"serverVersion":%s,"channels":[%s],"actions":[%s],"problems":[%s],"warnings":[%s]}\n' \
  "$ok" "$mode" "$(jstr "$cli_path")" "$(jstr "$cli_version")" "$(jstr "$node_version")" "$(jstr "$url")" "$token_set" "$instance_json" \
  "$(jstr "$channel")" "$(jstr "$agent")" "$(jstr "$server_version")" "$channels_json" "$actions" "$problems" "$warnings"

[ "$ok" = true ]
