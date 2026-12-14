#!/bin/sh
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd)
doctor="$repo/skills/agent-view/scripts/doctor.sh"
base="$repo/.cache/tests/doctor"
real_node=$(command -v node)
shbin=$(command -v sh)
rm -rf "$base"
mkdir -p "$base"

secret=avt_secret_test

tools="$base/tools"
mkdir -p "$tools"
for tool in sh awk sed grep cat head mktemp rm dirname env mkdir chmod cp tr; do
  ln -s "$(command -v "$tool")" "$tools/$tool"
done

fail() {
  echo "FAIL: $1: $2"
  exit 1
}

write_cli() {
  if [ "$2" = npm ]; then
    serve_body="[ -f \"$fx/serve.err\" ] && cat \"$fx/serve.err\" >&2
cat \"$fx/serve.out\"
exit \"\$(cat \"$fx/serve.rc\")\""
  else
    serve_body="echo '{\"error\":{\"code\":\"USAGE_ERROR\",\"message\":\"This agent-view CLI has no server, install the package with npm i -g @agent-view/cli\"}}' >&2
exit 2"
  fi
  cat > "$1" <<STUB
#!/bin/sh
case "\$1" in
  --version) echo "0.1.0"; exit 0 ;;
  serve)
    echo "\$*" >> "$calls"
    $serve_body
    ;;
  whoami)
    echo "whoami url=\${AGENT_VIEW_URL-unset} token=\${AGENT_VIEW_TOKEN+set} args=\$*" >> "$calls"
    [ -f "$fx/whoami.err" ] && cat "$fx/whoami.err" >&2
    [ -f "$fx/whoami.out" ] && cat "$fx/whoami.out"
    exit "\$(cat "$fx/whoami.rc")"
    ;;
esac
exit 9
STUB
  chmod +x "$1"
}

new_case() {
  case_name=$1
  cdir="$base/$1"
  rm -rf "${cdir:?}"
  stubs="$cdir/stubs"
  fx="$cdir/fx"
  home="$cdir/home"
  prefix="$cdir/prefix"
  calls="$cdir/calls"
  mkdir -p "$stubs" "$fx" "$home" "$cdir/tmp"
  : > "$calls"
  ln -s "$real_node" "$stubs/node"
  printf '0' > "$fx/whoami.rc"
  printf '0' > "$fx/serve.rc"
  cat > "$fx/whoami.out" <<'JSON'
{"agent":{"id":"1","name":"helper","color":"red","avatarUrl":null},"channels":[{"name":"general","topic":null,"access":"write"},{"name":"archive","topic":null,"access":"read"}],"serverVersion":"0.1.0"}
JSON
  cat > "$fx/serve.out" <<JSON
{"started":true,"url":"http://localhost:3300","ownerUrl":"http://localhost:3300/setup?code=ABCD-EFGH","agent":"agent","token":"$secret","pid":1,"port":3300,"config":"/h/agent-view.yaml","stateDir":"/h","log":"/h/server.log"}
JSON
  write_cli "$fx/npm-cli.sh" npm
  write_cli "$fx/curl-cli.sh" curl
  write_cli "$stubs/agent-view" npm
  cat > "$fx/installer.sh" <<STUB
d=\${AGENT_VIEW_INSTALL_DIR:-\$HOME/.local/bin}
mkdir -p "\$d"
cp "$fx/curl-cli.sh" "\$d/agent-view"
chmod +x "\$d/agent-view"
echo installed
STUB
  cat > "$stubs/curl" <<STUB
#!/bin/sh
echo "curl \$*" >> "$calls"
[ -f "$fx/curl.rc" ] && exit "\$(cat "$fx/curl.rc")"
cat "$fx/installer.sh"
STUB
  cat > "$stubs/npm" <<STUB
#!/bin/sh
echo "npm \$*" >> "$calls"
case "\$1" in
  prefix) echo "$prefix"; exit 0 ;;
  install)
    [ -f "$fx/npm-install.rc" ] && exit "\$(cat "$fx/npm-install.rc")"
    mkdir -p "$prefix/bin"
    cp "$fx/npm-cli.sh" "$prefix/bin/agent-view"
    chmod +x "$prefix/bin/agent-view"
    exit 0
    ;;
esac
exit 9
STUB
  chmod +x "$stubs/curl" "$stubs/npm"
  URL=https://chat.example.com
  TOKEN=$secret
  CHANNEL=""
  INSTALL_DIR=""
  LOCAL_BIN=0
  PREFIX_BIN=0
}

new_local() {
  new_case "$1"
  URL=""
  TOKEN=""
  PREFIX_BIN=1
}

run() {
  rc=0
  path_value=""
  if [ "$LOCAL_BIN" -eq 1 ]; then
    path_value="$home/.local/bin:"
  fi
  if [ "$PREFIX_BIN" -eq 1 ]; then
    path_value="$path_value$prefix/bin:"
  fi
  path_value="$path_value$stubs:$tools"
  env -i PATH="$path_value" HOME="$home" TMPDIR="$cdir/tmp" \
    ${URL:+AGENT_VIEW_URL="$URL"} \
    ${TOKEN:+AGENT_VIEW_TOKEN="$TOKEN"} \
    ${CHANNEL:+AGENT_VIEW_CHANNEL="$CHANNEL"} \
    ${INSTALL_DIR:+AGENT_VIEW_INSTALL_DIR="$INSTALL_DIR"} \
    "$shbin" "$doctor" "$@" > "$base/out" 2> "$base/err" || rc=$?
  if grep -F "$secret" "$base/out" "$base/err" > /dev/null; then
    fail "$case_name" "token appears in output"
  fi
  if grep -rF --exclude-dir=fx "$secret" "$cdir" > /dev/null; then
    fail "$case_name" "token appears in a file below the case directory"
  fi
}

parse() {
  "$real_node" -e '
    const d = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
    const path = process.argv[2].split(".");
    let v = d;
    for (const p of path) v = v === undefined || v === null ? undefined : v[p];
    process.stdout.write(v === undefined ? "undefined" : typeof v === "string" ? v : JSON.stringify(v));
  ' "$base/out" "$1"
}

expect() {
  got=$(parse "$1")
  [ "$got" = "$2" ] || fail "$case_name" "$1 is '$got', expected '$2'"
}

expect_exit() {
  [ "$rc" -eq "$1" ] || fail "$case_name" "exit $rc, expected $1, stdout: $(cat "$base/out"), stderr: $(cat "$base/err")"
}

codes() {
  "$real_node" -e '
    const d = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
    process.stdout.write(d[process.argv[2]].map((p) => p.code).join(","));
  ' "$base/out" "$1"
}

expect_codes() {
  got=$(codes problems)
  [ "$got" = "$1" ] || fail "$case_name" "problem codes '$got', expected '$1'"
}

expect_actions() {
  got=$(codes actions)
  [ "$got" = "$1" ] || fail "$case_name" "action codes '$got', expected '$1'"
}

expect_fix() {
  expect "problems.$1.fix" "$2"
}

expect_message() {
  expect "problems.$1.message" "$2"
}

has_call() {
  grep -Fx -e "$1" "$calls" > /dev/null || fail "$case_name" "call '$1' missing, calls: $(cat "$calls")"
}

no_call() {
  if grep -F -e "$1" "$calls" > /dev/null; then
    fail "$case_name" "unexpected call '$1', calls: $(cat "$calls")"
  fi
}

count_calls() {
  n=$(grep -c "^$1" "$calls" || true)
  [ "$n" -eq "$2" ] || fail "$case_name" "$n calls of '$1', expected $2, calls: $(cat "$calls")"
}

new_case remote-ok
run
expect_exit 0
expect_codes ""
expect_actions ""
expect ok true
expect mode remote
expect cli.version 0.1.0
expect cli.path "$stubs/agent-view"
expect url https://chat.example.com
expect tokenSet true
expect instance null
expect channel null
expect agent helper
expect serverVersion 0.1.0
expect channels '[{"name":"general","access":"write"},{"name":"archive","access":"read"}]'
expect actions '[]'
expect warnings '[]'
expect node "$("$real_node" --version)"
keys=$("$real_node" -e 'process.stdout.write(Object.keys(JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"))).join(","))' "$base/out")
[ "$keys" = "ok,mode,cli,node,url,tokenSet,instance,channel,agent,serverVersion,channels,actions,problems,warnings" ] || fail "$case_name" "key order '$keys'"
[ "$(wc -l < "$base/out")" -eq 1 ] || fail "$case_name" "output is not one line"
no_call serve
no_call npm
no_call curl
has_call "whoami url=https://chat.example.com token=set args=whoami"

new_case remote-trailing-slash
URL=https://chat.example.com//
run
expect_exit 0
expect url https://chat.example.com

new_case remote-install
rm "$stubs/agent-view"
LOCAL_BIN=1
run
expect_exit 0
expect_codes ""
expect_actions CLI_INSTALLED
expect "actions.0.message" "Installed the agent-view CLI from https://chat.example.com/cli/install.sh."
expect cli.path "$home/.local/bin/agent-view"
expect cli.version 0.1.0
has_call "curl -fsSL https://chat.example.com/cli/install.sh"
no_call npm
no_call serve
grep -F installed "$base/err" > /dev/null || fail "$case_name" "installer output not on stderr"
[ "$(wc -l < "$base/out")" -eq 1 ] || fail "$case_name" "installer output reached stdout"

new_case remote-install-custom-dir
rm "$stubs/agent-view"
INSTALL_DIR="$cdir/custom"
run
expect_exit 1
expect_codes CLI_NOT_ON_PATH
expect_actions CLI_INSTALLED
expect_fix 0 "Add $cdir/custom to PATH"
[ -x "$cdir/custom/agent-view" ] || fail "$case_name" "installer ignored AGENT_VIEW_INSTALL_DIR"

new_case remote-not-on-path
rm "$stubs/agent-view"
run
expect_exit 1
expect_codes CLI_NOT_ON_PATH
expect_actions CLI_INSTALLED
expect_fix 0 "Add $home/.local/bin to PATH"
expect cli.path null
no_call whoami

new_case remote-install-failed
rm "$stubs/agent-view"
printf '22' > "$fx/curl.rc"
run
expect_exit 1
expect_codes CLI_INSTALL_FAILED
expect_actions ""
expect_message 0 "scripts/install.sh failed with exit code 1."
expect_fix 0 "Run sh scripts/install.sh and read the error"
no_call whoami

new_case remote-url-invalid
URL=ftp://chat.example.com
run
expect_exit 1
expect_codes URL_INVALID
expect mode remote
expect_fix 0 "Export AGENT_VIEW_URL as an http or https URL"
no_call whoami

new_case remote-url-invalid-no-install
rm "$stubs/agent-view"
URL=ftp://chat.example.com
run
expect_exit 1
expect_codes URL_INVALID,CLI_MISSING
expect_message 1 "The agent-view CLI is not on PATH and was not installed because of the problems above."
expect_fix 1 "Fix the problems above and run scripts/doctor.sh again"
expect cli.path null
expect cli.version null
[ ! -s "$calls" ] || fail "$case_name" "install ran: $(cat "$calls")"

new_case remote-token-missing
TOKEN=""
run
expect_exit 1
expect_codes TOKEN_MISSING
expect tokenSet false
expect_fix 0 "Ask the owner to create an agent token and to export AGENT_VIEW_TOKEN in this environment"
no_call whoami
no_call serve

new_case remote-token-rejected
printf '3' > "$fx/whoami.rc"
printf '{"error":{"code":"UNAUTHENTICATED","message":"bad token"}}\n' > "$fx/whoami.err"
: > "$fx/whoami.out"
run
expect_exit 1
expect_codes TOKEN_REJECTED
expect_message 0 "The server rejected the token (exit code 3, error code UNAUTHENTICATED)."
expect_fix 0 "Ask the owner for a new agent token"
expect channels '[]'

new_case remote-unreachable
printf '1' > "$fx/whoami.rc"
printf '{"error":{"code":"NETWORK_ERROR","message":"down"}}\n' > "$fx/whoami.err"
: > "$fx/whoami.out"
CHANNEL=nowhere
run --require nowhere:write
expect_exit 1
expect_codes SERVER_UNREACHABLE
expect_message 0 "The server at https://chat.example.com is not reachable (exit code 1, error code NETWORK_ERROR)."
expect_fix 0 "Check AGENT_VIEW_URL and that the server is reachable"
expect agent null
expect serverVersion null

new_case remote-whoami-failed
printf '6' > "$fx/whoami.rc"
printf '{"error":{"code":"BAD_USER_INPUT","message":"x broke"}}\n' > "$fx/whoami.err"
: > "$fx/whoami.out"
run
expect_exit 1
expect_codes WHOAMI_FAILED
expect_fix 0 "Run agent-view whoami and read the error"
expect_message 0 "agent-view whoami failed with exit code 6, error code BAD_USER_INPUT: x broke."

new_case whoami-garbage
printf 'not json\n' > "$fx/whoami.out"
run
expect_exit 1
expect_codes WHOAMI_FAILED

new_case skipped-after-failure
printf '1' > "$fx/whoami.rc"
: > "$fx/whoami.out"
CHANNEL=nowhere
run --require nowhere:write --require other:read
expect_exit 1
expect_codes SERVER_UNREACHABLE

new_case node-missing
rm "$stubs/node"
run
expect_exit 1
expect_codes NODE_MISSING
expect node null
expect_fix 0 "Install Node.js 24 or newer"
expect agent null
expect channels '[]'
no_call whoami

new_case node-missing-cli-missing
rm "$stubs/node" "$stubs/agent-view"
run
expect_exit 1
expect_codes NODE_MISSING,CLI_MISSING
[ ! -s "$calls" ] || fail "$case_name" "install ran: $(cat "$calls")"

new_case node-old
rm "$stubs/node"
printf '#!/bin/sh\necho v22.1.0\n' > "$stubs/node"
chmod +x "$stubs/node"
run
expect_exit 1
expect_codes NODE_TOO_OLD
expect node v22.1.0
expect_fix 0 "Install Node.js 24 or newer"

new_case node-24
rm "$stubs/node"
printf '#!/bin/sh\nif [ "$1" = --version ]; then echo v24.0.0; exit 0; fi\nexec "%s" "$@"\n' "$real_node" > "$stubs/node"
chmod +x "$stubs/node"
run
expect_exit 0
expect node v24.0.0

new_case no-channels
printf '{"agent":{"name":"helper"},"channels":[],"serverVersion":"0.1.0"}\n' > "$fx/whoami.out"
run
expect_exit 1
expect_codes NO_CHANNELS
expect agent helper
expect_fix 0 "Ask the owner to grant this agent access to a channel in the channel settings"

new_case channel-not-accessible
CHANNEL=nowhere
run
expect_exit 1
expect_codes CHANNEL_NOT_ACCESSIBLE
expect channel nowhere
expect_fix 0 "Ask the owner to grant access to nowhere, or export AGENT_VIEW_CHANNEL with one of the listed channels"

new_case channel-hash
CHANNEL='#general'
run
expect_exit 0
expect channel general

new_case require-missing
run --require nowhere:read
expect_exit 1
expect_codes CHANNEL_MISSING
expect_fix 0 "Ask the owner to grant read access to nowhere"

new_case require-write-missing
run --require '#nowhere:write'
expect_exit 1
expect_codes CHANNEL_MISSING
expect_fix 0 "Ask the owner to grant write access to nowhere"

new_case require-read-only
run --require archive:write
expect_exit 1
expect_codes CHANNEL_READ_ONLY
expect_fix 0 "Ask the owner to grant write access to archive"

new_case require-ok
run --require '#general:write' --require archive:read --require '#archive:read'
expect_exit 0
expect_codes ""

new_case require-order
run --require zeta:read --require archive:write --require alpha:write
expect_exit 1
expect_codes CHANNEL_MISSING,CHANNEL_READ_ONLY,CHANNEL_MISSING
expect_message 0 "The channel zeta is not accessible for agent helper."

new_case whoami-warning
printf '{"warning":"cli version 0.0.9 differs from server 0.1.0"}\n' > "$fx/whoami.err"
run
expect_exit 0
expect warnings '["cli version 0.0.9 differs from server 0.1.0"]'

new_case escaping
URL='https://chat.example.com/a"b\c'
run
expect_exit 0
expect url 'https://chat.example.com/a"b\c'

new_local local-running
run
expect_exit 0
expect_codes ""
expect_actions INSTANCE_STARTED
expect "actions.0.message" "Started a local agent-view at http://localhost:3300."
expect ok true
expect mode local
expect url http://localhost:3300
expect tokenSet false
expect instance '{"started":true,"ownerUrl":"http://localhost:3300/setup?code=ABCD-EFGH","config":"/h/agent-view.yaml","log":"/h/server.log"}'
expect agent helper
keys=$("$real_node" -e 'process.stdout.write(Object.keys(JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"))).join(","))' "$base/out")
[ "$keys" = "ok,mode,cli,node,url,tokenSet,instance,channel,agent,serverVersion,channels,actions,problems,warnings" ] || fail "$case_name" "key order '$keys'"
count_calls serve 1
has_call "serve"
has_call "whoami url=unset token= args=whoami"
no_call npm
no_call curl

new_local local-already-running
printf '{"started":false,"url":"http://localhost:3300","token":"%s"}\n' "$secret" > "$fx/serve.out"
run
expect_exit 0
expect_actions ""
expect url http://localhost:3300
expect instance '{"started":false,"ownerUrl":null,"config":null,"log":null}'

new_local local-install
rm "$stubs/agent-view"
run
expect_exit 0
expect_codes ""
expect_actions NPM_CLI_INSTALLED,INSTANCE_STARTED
expect "actions.0.message" "Installed the latest @agent-view/cli with npm."
expect cli.path "$prefix/bin/agent-view"
has_call "npm install -g @agent-view/cli@latest"
count_calls serve 1
no_call curl
has_call "whoami url=unset token= args=whoami"

new_local local-replace-curl-cli
rm "$stubs/agent-view"
mkdir -p "$home/.local/bin"
cp "$fx/curl-cli.sh" "$home/.local/bin/agent-view"
LOCAL_BIN=1
run
expect_exit 0
expect_codes ""
expect_actions NPM_CLI_INSTALLED,CURL_CLI_REMOVED,INSTANCE_STARTED
expect "actions.1.message" "Removed $home/.local/bin/agent-view, an agent-view CLI without a server."
expect cli.path "$prefix/bin/agent-view"
[ ! -e "$home/.local/bin/agent-view" ] || fail "$case_name" "curl CLI not removed"
has_call "npm install -g @agent-view/cli@latest"
count_calls serve 2
no_call curl

new_local local-curl-cli-symlink
rm "$stubs/agent-view"
mkdir -p "$home/.local/bin"
ln -s "$fx/curl-cli.sh" "$home/.local/bin/agent-view"
LOCAL_BIN=1
run
expect_exit 1
expect_codes CLI_NO_SERVER
expect_actions NPM_CLI_INSTALLED
expect_message 0 "The agent-view CLI at $home/.local/bin/agent-view has no server."
expect_fix 0 "Remove $home/.local/bin/agent-view or put $prefix/bin before its folder on PATH"
[ -L "$home/.local/bin/agent-view" ] || fail "$case_name" "symlink was removed"
count_calls serve 2
no_call whoami

new_local local-curl-cli-npm-missing
rm "$stubs/agent-view" "$stubs/npm"
mkdir -p "$home/.local/bin"
cp "$fx/curl-cli.sh" "$home/.local/bin/agent-view"
LOCAL_BIN=1
run
expect_exit 1
expect_codes NPM_MISSING
count_calls serve 1
[ -e "$home/.local/bin/agent-view" ] || fail "$case_name" "curl CLI removed"

new_local local-curl-cli-install-failed
rm "$stubs/agent-view"
mkdir -p "$home/.local/bin"
cp "$fx/curl-cli.sh" "$home/.local/bin/agent-view"
LOCAL_BIN=1
printf '1' > "$fx/npm-install.rc"
run
expect_exit 1
expect_codes NPM_INSTALL_FAILED
expect_actions ""
[ -e "$home/.local/bin/agent-view" ] || fail "$case_name" "curl CLI removed"

new_local local-curl-cli-not-on-path-after-removal
rm "$stubs/agent-view"
mkdir -p "$home/.local/bin"
cp "$fx/curl-cli.sh" "$home/.local/bin/agent-view"
LOCAL_BIN=1
PREFIX_BIN=0
run
expect_exit 1
expect_codes CLI_NOT_ON_PATH
expect_actions NPM_CLI_INSTALLED,CURL_CLI_REMOVED
expect_fix 0 "Add $prefix/bin to PATH"

new_local local-npm-missing
rm "$stubs/agent-view" "$stubs/npm"
run
expect_exit 1
expect_codes NPM_MISSING
expect_message 0 "npm is not on PATH, it installs the agent-view CLI with a server."
expect_fix 0 "Install npm, it comes with Node.js, or ask the owner for the URL of an existing agent-view server and export AGENT_VIEW_URL"
expect url null
[ ! -s "$calls" ] || fail "$case_name" "calls happened: $(cat "$calls")"

new_local local-npm-install-failed
rm "$stubs/agent-view"
printf '1' > "$fx/npm-install.rc"
run
expect_exit 1
expect_codes NPM_INSTALL_FAILED
expect_message 0 "npm install -g @agent-view/cli@latest failed (install.sh exit code 1)."
expect_fix 0 "Run npm install -g @agent-view/cli@latest and read the error. When the global npm folder is not writable, run npm config set prefix ~/.local and add ~/.local/bin to PATH"
no_call serve

new_local local-not-on-path
rm "$stubs/agent-view"
PREFIX_BIN=0
run
expect_exit 1
expect_codes CLI_NOT_ON_PATH
expect_actions NPM_CLI_INSTALLED
expect_fix 0 "Add $prefix/bin to PATH"
no_call serve

new_local local-serve-failed
printf '1' > "$fx/serve.rc"
printf '{"error":{"code":"PORT_IN_USE","message":"port 3300 is taken"}}\n' > "$fx/serve.err"
: > "$fx/serve.out"
run
expect_exit 1
expect_codes SERVE_FAILED
expect_message 0 "agent-view serve failed with exit code 1, error code PORT_IN_USE: port 3300 is taken."
expect_fix 0 "Read the error in the message, agent-view status shows the instance and its config"
expect url null
expect instance null
no_call whoami

new_local local-serve-failed-plain
printf '4' > "$fx/serve.rc"
: > "$fx/serve.out"
run
expect_exit 1
expect_codes SERVE_FAILED
expect_message 0 "agent-view serve failed with exit code 4."

new_local local-serve-garbage
printf 'not json at all\n' > "$fx/serve.out"
run
expect_exit 1
expect_codes SERVE_FAILED
expect_message 0 "agent-view serve exited 0 but printed no readable instance info."
expect_fix 0 "Read the error in the message, agent-view status shows the instance and its config"
no_call whoami

new_local local-token-without-url
TOKEN=$secret
run
expect_exit 1
expect_codes TOKEN_WITHOUT_URL
expect tokenSet true
expect_fix 0 "Ask the owner for the agent-view URL that belongs to the token and export AGENT_VIEW_URL, or unset AGENT_VIEW_TOKEN to use a local agent-view"
[ ! -s "$calls" ] || fail "$case_name" "calls happened: $(cat "$calls")"

new_local local-token-without-url-no-cli
TOKEN=$secret
rm "$stubs/agent-view"
run
expect_exit 1
expect_codes TOKEN_WITHOUT_URL,CLI_MISSING
[ ! -s "$calls" ] || fail "$case_name" "calls happened: $(cat "$calls")"

new_local local-node-missing-cli-missing
rm "$stubs/node" "$stubs/agent-view"
run
expect_exit 1
expect_codes NODE_MISSING,CLI_MISSING
[ ! -s "$calls" ] || fail "$case_name" "calls happened: $(cat "$calls")"

new_local local-warnings
printf '{"warning":"dispatcher is off"}\n{"warning":"bound to all interfaces"}\n' > "$fx/serve.err"
printf '{"warning":"cli version differs"}\n' > "$fx/whoami.err"
run
expect_exit 0
expect warnings '["dispatcher is off","bound to all interfaces","cli version differs"]'

new_local local-token-rejected
printf '3' > "$fx/whoami.rc"
printf '{"error":{"code":"UNAUTHENTICATED","message":"bad token"}}\n' > "$fx/whoami.err"
: > "$fx/whoami.out"
run
expect_exit 1
expect_codes TOKEN_REJECTED
expect_fix 0 "Ask the owner to rotate the token of agent agent in the agent-view settings, the instance writes the new token file itself"

new_local local-unreachable
printf '1' > "$fx/whoami.rc"
printf '{"error":{"code":"NETWORK_ERROR","message":"down"}}\n' > "$fx/whoami.err"
: > "$fx/whoami.out"
run
expect_exit 1
expect_codes SERVER_UNREACHABLE
expect_message 0 "The server at http://localhost:3300 is not reachable (exit code 1, error code NETWORK_ERROR)."
expect_fix 0 "Run agent-view status and read the server log /h/server.log"
expect instance '{"started":true,"ownerUrl":"http://localhost:3300/setup?code=ABCD-EFGH","config":"/h/agent-view.yaml","log":"/h/server.log"}'

new_local local-whoami-failed
printf '6' > "$fx/whoami.rc"
printf '{"error":{"code":"BAD_USER_INPUT","message":"x broke"}}\n' > "$fx/whoami.err"
: > "$fx/whoami.out"
run
expect_exit 1
expect_codes WHOAMI_FAILED
expect_message 0 "agent-view whoami failed with exit code 6, error code BAD_USER_INPUT: x broke."
expect_fix 0 "Run agent-view whoami and read the error"

new_local local-no-channels
printf '{"agent":{"name":"helper"},"channels":[],"serverVersion":"0.1.0"}\n' > "$fx/whoami.out"
run
expect_exit 1
expect_codes NO_CHANNELS

new_case usage-require
run --require general
expect_exit 2
[ ! -s "$base/out" ] || fail "$case_name" "usage error printed JSON"
grep -Fx "doctor.sh: --require takes <channel>:read or <channel>:write, got 'general'" "$base/err" > /dev/null || fail "$case_name" "message: $(cat "$base/err")"
[ ! -s "$calls" ] || fail "$case_name" "calls happened"

new_case usage-require-bad-access
run --require general:admin
expect_exit 2
[ ! -s "$base/out" ] || fail "$case_name" "usage error printed JSON"

new_case usage-require-colon
run --require a:b:read
expect_exit 2

new_case usage-require-empty
run --require '#:read'
expect_exit 2

new_case usage-require-none
run --require
expect_exit 2
grep -Fx "doctor.sh: --require takes <channel>:read or <channel>:write, got ''" "$base/err" > /dev/null || fail "$case_name" "message: $(cat "$base/err")"

new_local usage-unknown
rm "$stubs/agent-view"
run --bogus
expect_exit 2
[ ! -s "$base/out" ] || fail "$case_name" "usage error printed JSON"
grep -Fx "doctor.sh: unknown argument '--bogus', usage: doctor.sh [--require <channel>:<read|write>]..." "$base/err" > /dev/null || fail "$case_name" "message: $(cat "$base/err")"
[ ! -s "$calls" ] || fail "$case_name" "calls happened: $(cat "$calls")"

echo "doctor: all cases passed"
