#!/bin/sh
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd)
timer="$repo/skills/av-kitchen-brain/scripts/timer.sh"
asset="$repo/skills/av-kitchen-brain/assets/widgets/timer.json"
base="$repo/.cache/tests/timer"
real_node=$(command -v node)
rm -rf "$base"
mkdir -p "$base"

fail() {
  echo "FAIL: $1: $2"
  exit 1
}

new_case() {
  case_name=$1
  dir="$base/$1"
  stubs="$dir/stubs"
  rm -rf "$dir"
  mkdir -p "$stubs"
  ln -s "$real_node" "$stubs/node"
  cat > "$stubs/agent-view" <<'STUB'
#!/bin/sh
dir=$(dirname "$0")
n=$(($(cat "$dir/count" 2> /dev/null || echo 0) + 1))
printf '%s' "$n" > "$dir/count"
{
  for a in "$@"; do printf '[%s]' "$a"; done
  printf '\n'
} >> "$dir/calls.log"
cat > "$dir/stdin.$n"
sub="$1"
[ "$sub" = widget ] && sub="widget $2"
key=$(printf '%s' "$sub" | tr ' ' '-')
if [ -f "$dir/$key.rc" ]; then
  [ -f "$dir/$key.err" ] && cat "$dir/$key.err" >&2
  exit "$(cat "$dir/$key.rc")"
fi
[ -f "$dir/$key.out" ] && cat "$dir/$key.out"
exit 0
STUB
  chmod +x "$stubs/agent-view"
  printf '{"id":"W","messageId":"TM1","definition":{}}\n' > "$stubs/widget-post.out"
  path_value="$stubs:/usr/bin:/bin"
}

run() {
  rc=0
  env -i PATH="$path_value" HOME="$base" TZ=UTC sh "$timer" "$@" < /dev/null > "$dir/out" 2> "$dir/err" || rc=$?
}

calls() {
  cat "$stubs/calls.log" 2> /dev/null || true
}

expect_rc() {
  [ "$rc" -eq "$1" ] || fail "$case_name" "exit $rc, expected $1"
}

expect_calls() {
  got=$(calls)
  [ "$got" = "$1" ] || fail "$case_name" "calls were '$got', expected '$1'"
}

expect_err() {
  got=$(cat "$dir/err")
  [ "$got" = "$1" ] || fail "$case_name" "stderr was '$got', expected '$1'"
}

expect_out() {
  got=$(cat "$dir/out")
  [ "$got" = "$1" ] || fail "$case_name" "stdout was '$got', expected '$1'"
  printf '%s' "$got" | "$real_node" -e 'JSON.parse(require("fs").readFileSync(0, "utf8"))' || fail "$case_name" "stdout is not JSON"
}

json_equal() {
  "$real_node" -e '
const fs = require("fs");
const a = JSON.stringify(JSON.parse(fs.readFileSync(process.argv[1], "utf8")));
const b = JSON.stringify(JSON.parse(fs.readFileSync(process.argv[2], "utf8")));
process.exit(a === b ? 0 : 1);
' -- "$1" "$2" || fail "$case_name" "$3"
}

make_get() {
  "$real_node" -e '
const [title, state, label, tone, value] = process.argv.slice(1);
const blocks = [{ type: "BADGE", id: "state", label, tone: "WARNING" }];
if (state === "running") {
  blocks.push({ type: "BUTTON", id: "cancel", label: "Cancel", value, tone: "DANGER" });
}
console.log(JSON.stringify({ id: "W", messageId: "TM1", definition: { title, blocks }, createdAt: "x", updatedAt: "x" }));
' -- "$@"
}

start_value=2026-12-10T18:00:00Z/2026-12-10T18:09:00Z
running_get() {
  make_get "Timer: Pasta" running Running WARNING "$start_value" > "$stubs/widget-get.out"
}

new_case start
run start M1 Pasta 9 --now 2026-12-10T18:00:00Z
expect_rc 0
expect_calls '[widget][post][-][--reply][M1][--body][Timer: Pasta]
[pin][TM1]'
json_equal "$stubs/stdin.1" "$asset" "posted widget differs from assets/widgets/timer.json"
expect_out '{"messageId":"TM1","label":"Pasta","state":"running","start":"2026-12-10T18:00:00Z","end":"2026-12-10T18:09:00Z","remainingSeconds":540}'

for spec in "9m|2026-12-10T18:09:00Z|540" "90s|2026-12-10T18:01:30Z|90" "1m30s|2026-12-10T18:01:30Z|90" "1440|2026-12-11T18:00:00Z|86400"; do
  d=${spec%%|*}
  rest=${spec#*|}
  e=${rest%%|*}
  r=${rest#*|}
  new_case "duration-$d"
  run start M1 Pasta "$d" --now 2026-12-10T18:00:00Z
  expect_rc 0
  expect_out "{\"messageId\":\"TM1\",\"label\":\"Pasta\",\"state\":\"running\",\"start\":\"2026-12-10T18:00:00Z\",\"end\":\"$e\",\"remainingSeconds\":$r}"
done

new_case long-remaining
run start M1 Rice 60 --now 2026-12-10T18:00:00Z
expect_rc 0
"$real_node" -e '
const w = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
process.exit(w.blocks[2].items[2].value === "1:00:00" ? 0 : 1);
' -- "$stubs/stdin.1" || fail "$case_name" "remaining is not 1:00:00"

new_case bad-duration
run start M1 Pasta abc
expect_rc 2
expect_err "timer.sh: duration must be like 9, 9m, 90s or 1m30s, got 'abc'"
expect_calls ""

new_case zero-duration
run start M1 Pasta 0
expect_rc 2
expect_err "timer.sh: duration must be like 9, 9m, 90s or 1m30s, got '0'"
expect_calls ""

new_case empty-label
run start M1 "" 9
expect_rc 2
expect_err "timer.sh: label must be 1 to 40 characters on one line"
expect_calls ""

new_case long-label
run start M1 "12345678901234567890123456789012345678901" 9
expect_rc 2
expect_err "timer.sh: label must be 1 to 40 characters on one line"
expect_calls ""

new_case unknown-subcommand
run stop M1
expect_rc 2
expect_err "timer.sh: usage: timer.sh start <messageId> <label> <duration> | tick <messageId> | cancel <messageId> [--now <time>]"
expect_calls ""

new_case bad-now
run tick M1 --now nope
expect_rc 2
expect_err "timer.sh: --now must be an ISO 8601 time, got 'nope'"
expect_calls ""

new_case tick-half
running_get
run tick TM1 --now 2026-12-10T18:04:30Z
expect_rc 0
expect_calls '[widget][get][TM1]
[widget][set][TM1][-]'
expect_out '{"messageId":"TM1","label":"Pasta","state":"running","start":"2026-12-10T18:00:00Z","end":"2026-12-10T18:09:00Z","remainingSeconds":270}'
"$real_node" -e '
const w = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
const ok = w.blocks[0].label === "Running" && w.blocks[1].value === 50 && w.blocks[2].items[2].value === "4:30" && w.blocks.length === 4;
process.exit(ok ? 0 : 1);
' -- "$stubs/stdin.2" || fail "$case_name" "running widget has wrong progress or remaining"

new_case tick-after-end
running_get
run tick TM1 --now 2026-12-10T18:09:00Z
expect_rc 0
expect_calls '[widget][get][TM1]
[widget][set][TM1][-]
[pin][TM1][--remove]'
expect_out '{"messageId":"TM1","label":"Pasta","state":"finished","start":"2026-12-10T18:00:00Z","end":"2026-12-10T18:09:00Z","remainingSeconds":0}'
"$real_node" -e '
const w = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
const f = w.blocks[2].items;
const ok = w.blocks[0].label === "Done" && w.blocks[0].tone === "success" && w.blocks[1].value === 100 && f[2].value === "0:00" && w.blocks.length === 3;
process.exit(ok ? 0 : 1);
' -- "$stubs/stdin.2" || fail "$case_name" "done widget is wrong"

new_case tick-done
make_get "Timer: Pasta" "done" Done SUCCESS "" > "$stubs/widget-get.out"
run tick TM1 --now 2026-12-10T18:20:00Z
expect_rc 0
expect_calls '[widget][get][TM1]'
expect_out '{"messageId":"TM1","label":"Pasta","state":"done","start":null,"end":null,"remainingSeconds":null}'

new_case cancel-cancelled
make_get "Timer: Pasta" cancelled Cancelled NEUTRAL "" > "$stubs/widget-get.out"
run cancel TM1 --now 2026-12-10T18:20:00Z
expect_rc 0
expect_calls '[widget][get][TM1]'
expect_out '{"messageId":"TM1","label":"Pasta","state":"cancelled","start":null,"end":null,"remainingSeconds":null}'

new_case cancel-running
running_get
run cancel TM1 --now 2026-12-10T18:03:00Z
expect_rc 0
expect_calls '[widget][get][TM1]
[widget][set][TM1][-]
[pin][TM1][--remove]'
expect_out '{"messageId":"TM1","label":"Pasta","state":"cancelled","start":"2026-12-10T18:00:00Z","end":"2026-12-10T18:09:00Z","remainingSeconds":360}'
"$real_node" -e '
const w = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
const f = w.blocks[2].items;
const ok = w.blocks[0].label === "Cancelled" && w.blocks[0].tone === "neutral" && w.blocks[1].value === 33 && f[2].value === "-" && w.blocks.length === 3;
process.exit(ok ? 0 : 1);
' -- "$stubs/stdin.2" || fail "$case_name" "cancelled widget is wrong"

new_case no-timer-widget
printf '%s\n' '{"id":"W","messageId":"X1","definition":{"title":"Other","blocks":[{"type":"TEXT","id":null,"text":"hi"}]}}' > "$stubs/widget-get.out"
run tick X1
expect_rc 1
expect_err "timer.sh: message X1 has no timer widget"
expect_calls '[widget][get][X1]'

new_case get-fails
printf '4' > "$stubs/widget-get.rc"
printf 'agent-view: no widget\n' > "$stubs/widget-get.err"
run tick TM1
expect_rc 1
expect_err "agent-view: no widget
timer.sh: agent-view widget get failed with exit 4"
expect_calls '[widget][get][TM1]'

new_case post-fails
printf '5' > "$stubs/widget-post.rc"
printf 'agent-view: no access\n' > "$stubs/widget-post.err"
run start M1 Pasta 9
expect_rc 1
expect_err "agent-view: no access
timer.sh: agent-view widget post failed with exit 5"

new_case no-node
rm -f "$stubs/node"
run start M1 Pasta 9
expect_rc 2
expect_err "timer.sh: node is required"
expect_calls ""

echo "timer.test.sh: ok"
