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

problems=""

problem() {
  item=$(printf '{"code":"%s","message":"%s","fix":"%s"}' "$1" "$(esc "$2")" "$(esc "$3")")
  if [ -n "$problems" ]; then
    problems="$problems,"
  fi
  problems="$problems$item"
}

node_version=""
cli_path=""
cli_version=""
agent=""
server_version=""
channels=""
warnings=""
node_ok=0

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

cli_ok=0
if cli_path=$(command -v agent-view 2>/dev/null); then
  cli_ok=1
  cli_version=$(agent-view --version 2>/dev/null | head -n 1 || true)
else
  cli_path=""
  problem CLI_MISSING "The agent-view CLI is not on PATH." "Run scripts/install.sh with AGENT_VIEW_URL set"
fi

url=${AGENT_VIEW_URL:-}
url_ok=0
if [ -z "$url" ]; then
  problem URL_MISSING "AGENT_VIEW_URL is not set." "Ask the owner for the agent-view URL and export AGENT_VIEW_URL"
else
  while [ "${url%/}" != "$url" ]; do
    url=${url%/}
  done
  case "$url" in
    http://* | https://*) url_ok=1 ;;
    *) problem URL_INVALID "AGENT_VIEW_URL '$url' does not start with http:// or https://." "Export AGENT_VIEW_URL as an http or https URL" ;;
  esac
fi

token_set=false
if [ -n "${AGENT_VIEW_TOKEN:-}" ]; then
  token_set=true
else
  problem TOKEN_MISSING "AGENT_VIEW_TOKEN is not set." "Ask the owner to create an agent token and to export AGENT_VIEW_TOKEN in this environment"
fi

channel=${AGENT_VIEW_CHANNEL:-}
channel=${channel#\#}

whoami_ran=0
if [ "$node_ok" -eq 1 ] && [ "$cli_ok" -eq 1 ] && [ "$url_ok" -eq 1 ] && [ "$token_set" = true ]; then
  errfile=$(mktemp)
  trap 'rm -f "$errfile"' EXIT
  rc=0
  out=$(agent-view whoami 2>"$errfile") || rc=$?
  warnings=$(node -e '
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
    code=$(node -e '
      const lines = require("fs").readFileSync(process.argv[1], "utf8").split("\n");
      let code = "";
      for (const line of lines) {
        try {
          const d = JSON.parse(line);
          if (d && d.error && typeof d.error.code === "string") code = d.error.code;
        } catch (e) {}
      }
      process.stdout.write(code);
    ' "$errfile" 2>/dev/null || true)
    case "$rc" in
      3) problem TOKEN_REJECTED "The server rejected the token (exit code 3${code:+, error code $code})." "Ask the owner for a new agent token" ;;
      1) problem SERVER_UNREACHABLE "The server at $url is not reachable (exit code 1${code:+, error code $code})." "Check AGENT_VIEW_URL and that the server is reachable" ;;
      *) problem WHOAMI_FAILED "agent-view whoami failed with exit code $rc${code:+ and error code $code}." "Run agent-view whoami and read the error" ;;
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

printf '{"ok":%s,"cli":{"path":%s,"version":%s},"node":%s,"url":%s,"tokenSet":%s,"channel":%s,"agent":%s,"serverVersion":%s,"channels":[%s],"problems":[%s],"warnings":[%s]}\n' \
  "$ok" "$(jstr "$cli_path")" "$(jstr "$cli_version")" "$(jstr "$node_version")" "$(jstr "$url")" "$token_set" \
  "$(jstr "$channel")" "$(jstr "$agent")" "$(jstr "$server_version")" "$channels_json" "$problems" "$warnings"

[ "$ok" = true ]
