#!/bin/sh
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd)
doctor="$repo/skills/agent-view/scripts/doctor.sh"
base="$repo/.cache/tests/doctor"
real_node=$(command -v node)
rm -rf "$base"
mkdir -p "$base"

secret=avt_secret_test

fail() {
  echo "FAIL: $1: $2"
  exit 1
}

new_case() {
  stubs="$base/$1/stubs"
  rm -rf "${base:?}/$1"
  mkdir -p "$stubs"
  ln -s "$real_node" "$stubs/node"
  cat > "$stubs/agent-view" <<'STUB'
#!/bin/sh
dir=$(dirname "$0")
case "$1" in
  --version) echo "0.1.0"; exit 0 ;;
  whoami)
    [ -f "$dir/whoami.err" ] && cat "$dir/whoami.err" >&2
    [ -f "$dir/whoami.out" ] && cat "$dir/whoami.out"
    exit "$(cat "$dir/whoami.rc")"
    ;;
esac
exit 9
STUB
  chmod +x "$stubs/agent-view"
  printf '0' > "$stubs/whoami.rc"
  cat > "$stubs/whoami.out" <<'JSON'
{"agent":{"id":"1","name":"helper","color":"red","avatarUrl":null},"channels":[{"name":"general","topic":null,"access":"write"},{"name":"archive","topic":null,"access":"read"}],"serverVersion":"0.1.0"}
JSON
  case_name=$1
  URL=https://chat.example.com
  TOKEN=$secret
  CHANNEL=""
  PATH_VALUE="$stubs:/usr/bin:/bin"
}

run() {
  rc=0
  env -i PATH="$PATH_VALUE" HOME="$base" \
    ${URL:+AGENT_VIEW_URL="$URL"} \
    ${TOKEN:+AGENT_VIEW_TOKEN="$TOKEN"} \
    ${CHANNEL:+AGENT_VIEW_CHANNEL="$CHANNEL"} \
    sh "$doctor" "$@" > "$base/out" 2> "$base/err" || rc=$?
  if grep -F "$secret" "$base/out" "$base/err" > /dev/null; then
    fail "$case_name" "token appears in output"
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
    process.stdout.write(d.problems.map((p) => p.code).join(","));
  ' "$base/out"
}

expect_codes() {
  got=$(codes)
  [ "$got" = "$1" ] || fail "$case_name" "problem codes '$got', expected '$1'"
}

expect_fix() {
  expect "problems.$1.fix" "$2"
}

new_case ok
run
expect_exit 0
expect_codes ""
expect ok true
expect cli.version 0.1.0
expect cli.path "$stubs/agent-view"
expect url https://chat.example.com
expect tokenSet true
expect channel null
expect agent helper
expect serverVersion 0.1.0
expect channels '[{"name":"general","access":"write"},{"name":"archive","access":"read"}]'
expect warnings '[]'
expect node "$("$real_node" --version)"
keys=$("$real_node" -e 'process.stdout.write(Object.keys(JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"))).join(","))' "$base/out")
[ "$keys" = "ok,cli,node,url,tokenSet,channel,agent,serverVersion,channels,problems,warnings" ] || fail ok "key order '$keys'"
[ "$(wc -l < "$base/out")" -eq 1 ] || fail ok "output is not one line"

new_case trailing-slash
URL=https://chat.example.com//
run
expect_exit 0
expect url https://chat.example.com

new_case node-missing
rm "$stubs/node"
run
expect_exit 1
expect_codes NODE_MISSING
expect node null
expect ok false
expect_fix 0 "Install Node.js 24 or newer"
expect agent null
expect channels '[]'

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

new_case cli-missing
rm "$stubs/agent-view"
run
expect_exit 1
expect_codes CLI_MISSING
expect cli.path null
expect cli.version null
expect_fix 0 "Run scripts/install.sh with AGENT_VIEW_URL set"

new_case url-missing
URL=""
run
expect_exit 1
expect_codes URL_MISSING
expect url null
expect_fix 0 "Ask the owner for the agent-view URL and export AGENT_VIEW_URL"

new_case url-invalid
URL=ftp://chat.example.com
run
expect_exit 1
expect_codes URL_INVALID
expect_fix 0 "Export AGENT_VIEW_URL as an http or https URL"

new_case token-missing
TOKEN=""
run
expect_exit 1
expect_codes TOKEN_MISSING
expect tokenSet false
expect_fix 0 "Ask the owner to create an agent token and to export AGENT_VIEW_TOKEN in this environment"

new_case several-problems
rm "$stubs/node" "$stubs/agent-view"
URL=""
TOKEN=""
run
expect_exit 1
expect_codes NODE_MISSING,CLI_MISSING,URL_MISSING,TOKEN_MISSING
expect agent null

new_case token-rejected
printf '3' > "$stubs/whoami.rc"
printf '{"error":{"code":"UNAUTHENTICATED","message":"bad token"}}\n' > "$stubs/whoami.err"
: > "$stubs/whoami.out"
run
expect_exit 1
expect_codes TOKEN_REJECTED
expect_fix 0 "Ask the owner for a new agent token"
expect channels '[]'

new_case unreachable
printf '1' > "$stubs/whoami.rc"
printf '{"error":{"code":"NETWORK_ERROR","message":"down"}}\n' > "$stubs/whoami.err"
: > "$stubs/whoami.out"
CHANNEL=nowhere
run --require nowhere:write
expect_exit 1
expect_codes SERVER_UNREACHABLE
expect_fix 0 "Check AGENT_VIEW_URL and that the server is reachable"
expect agent null
expect serverVersion null

new_case whoami-failed
printf '6' > "$stubs/whoami.rc"
printf '{"error":{"code":"BAD_USER_INPUT","message":"x"}}\n' > "$stubs/whoami.err"
: > "$stubs/whoami.out"
run
expect_exit 1
expect_codes WHOAMI_FAILED
expect_fix 0 "Run agent-view whoami and read the error"
msg=$(parse problems.0.message)
case "$msg" in
  *6*BAD_USER_INPUT*) ;;
  *) fail whoami-failed "message '$msg' names neither exit code nor error code" ;;
esac

new_case whoami-garbage
printf 'not json\n' > "$stubs/whoami.out"
run
expect_exit 1
expect_codes WHOAMI_FAILED

new_case skipped-after-failure
printf '1' > "$stubs/whoami.rc"
: > "$stubs/whoami.out"
CHANNEL=nowhere
run --require nowhere:write --require other:read
expect_exit 1
expect_codes SERVER_UNREACHABLE

new_case no-channels
printf '{"agent":{"name":"helper"},"channels":[],"serverVersion":"0.1.0"}\n' > "$stubs/whoami.out"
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
expect problems.0.message "The channel zeta is not accessible for agent helper."

new_case warning
printf '{"warning":"cli version 0.0.9 differs from server 0.1.0"}\n' > "$stubs/whoami.err"
run
expect_exit 0
expect warnings '["cli version 0.0.9 differs from server 0.1.0"]'

new_case usage-require
run --require general
expect_exit 2
[ ! -s "$base/out" ] || fail "$case_name" "usage error printed JSON"
grep -Fx "doctor.sh: --require takes <channel>:read or <channel>:write, got 'general'" "$base/err" > /dev/null || fail "$case_name" "message: $(cat "$base/err")"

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

new_case usage-unknown
run --bogus
expect_exit 2
[ ! -s "$base/out" ] || fail "$case_name" "usage error printed JSON"
grep -Fx "doctor.sh: unknown argument '--bogus', usage: doctor.sh [--require <channel>:<read|write>]..." "$base/err" > /dev/null || fail "$case_name" "message: $(cat "$base/err")"

new_case escaping
URL='https://chat.example.com/a"b\c'
run
expect_exit 0
expect url 'https://chat.example.com/a"b\c'

