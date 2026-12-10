#!/bin/sh
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd)
script="$repo/skills/av-kitchen-brain/scripts/reminders.sh"
base="$repo/.cache/tests/reminders"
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
printf '%s\n' "$*" >> "$dir/calls"
n=$(wc -l < "$dir/calls" | tr -d ' ')
if [ "$1" = "--channel" ]; then
  shift 2
fi
case "$1 $2" in
  "canvas list")
    [ -f "$dir/list.rc" ] && { echo '{"error":{"code":"NETWORK_ERROR"}}' >&2; exit "$(cat "$dir/list.rc")"; }
    cat "$dir/list.json"
    ;;
  "canvas get")
    c=0
    [ -f "$dir/get-$3.count" ] && c=$(cat "$dir/get-$3.count")
    c=$((c + 1))
    printf '%s' "$c" > "$dir/get-$3.count"
    if [ -f "$dir/get-$3.$c.json" ]; then
      cat "$dir/get-$3.$c.json"
    else
      cat "$dir/get-$3.json"
    fi
    ;;
  "canvas create")
    cat > "$dir/stdin.$n"
    echo '{"id":"01NEW","number":7,"title":"x","version":1}'
    ;;
  "canvas update")
    cat > "$dir/stdin.$n"
    f=0
    [ -f "$dir/update.fail" ] && f=$(cat "$dir/update.fail")
    u=0
    [ -f "$dir/update.count" ] && u=$(cat "$dir/update.count")
    u=$((u + 1))
    printf '%s' "$u" > "$dir/update.count"
    if [ "$u" -le "$f" ]; then
      echo '{"error":{"code":"CONFLICT"}}' >&2
      exit 6
    fi
    if [ -f "$dir/update.rc" ]; then
      echo '{"error":{"code":"FORBIDDEN"}}' >&2
      exit "$(cat "$dir/update.rc")"
    fi
    echo '{"id":"x","version":9}'
    ;;
esac
STUB
  chmod +x "$stubs/agent-view"
  : > "$dir/calls"
  : > "$stubs/calls"
  rm -f "$dir/calls"
}

calls_file() {
  echo "$stubs/calls"
}

run() {
  rc=0
  env -i PATH="$stubs:/usr/bin:/bin" HOME="$base" TZ=UTC sh "$script" "$@" > "$dir/out" 2> "$dir/err" || rc=$?
}

run_nonode() {
  rc=0
  mkdir -p "$dir/nonode"
  cp "$stubs/agent-view" "$dir/nonode/agent-view"
  env -i PATH="$dir/nonode:/usr/bin:/bin" HOME="$base" TZ=UTC sh "$script" "$@" > "$dir/out" 2> "$dir/err" || rc=$?
}

expect_rc() {
  [ "$rc" -eq "$1" ] || fail "$case_name" "exit code $rc, expected $1 (stderr: $(cat "$dir/err"))"
}

expect_err() {
  [ "$(cat "$dir/err")" = "$1" ] || fail "$case_name" "stderr '$(cat "$dir/err")', expected '$1'"
}

expect_nocalls() {
  [ ! -s "$stubs/calls" ] || fail "$case_name" "agent-view was called: $(cat "$stubs/calls")"
}

expect_json() {
  node -e '
const fs = require("fs");
const out = fs.readFileSync(process.argv[1], "utf8");
if (!out.endsWith("\n") || out.slice(0, -1).includes("\n")) { console.log("not exactly one line"); process.exit(1); }
const a = JSON.stringify(JSON.parse(out));
const e = JSON.stringify(JSON.parse(process.argv[2]));
if (a !== e) { console.log(a + " != " + e); process.exit(1); }
' "$dir/out" "$1" > "$dir/cmp" 2>&1 || fail "$case_name" "output differs: $(cat "$dir/cmp")"
}

expect_text() {
  printf '%s' "$2" > "$dir/expected.txt"
  cmp -s "$1" "$dir/expected.txt" || fail "$case_name" "text of $1 differs from expected"
}

call_count() {
  grep -c "$1" "$stubs/calls" || true
}

rbody() {
  printf -- '---\nschedule: %s\n%snext: %s\naction: %s\nprompt: %s\n---\n\nSome text.\nMore text.\n' "$1" "$2" "$3" "$4" "$5"
}

fixture() {
  printf '%s' "$5" > "$dir/body.tmp"
  node -e '
const fs = require("fs");
const [file, id, number, title, version, bodyFile] = process.argv.slice(1);
fs.writeFileSync(file, JSON.stringify({ id, number: Number(number), pinned: false, title, body: fs.readFileSync(bodyFile, "utf8"), version: Number(version) }));
' "$stubs/get-$1.json" "$1" "$2" "$3" "$4" "$dir/body.tmp"
}

set_list() {
  node -e '
const items = process.argv.slice(1).map((a) => { const [id, number, title] = a.split("|"); return { id, number: Number(number), pinned: false, title, length: 10 }; });
process.stdout.write(JSON.stringify({ canvases: items }));
' "$@" > "$stubs/list.json"
}

ADD_TAIL='A kitchen reminder. Edit `enabled`, `schedule` or `next` above to pause or move it, and delete this canvas to delete it. `schedule` is `daily HH:MM` or `once YYYY-MM-DDTHH:MM`, times are local to the machine the agent runs on. When you change `schedule`, also set `next` to the next time it should fire. Nothing fires while no agent session runs.'

new_case add-daily-before
run add "Tonight check" "daily 17:00" questionnaire "What does tonight look like?" --now 2026-12-10T16:59:30Z
expect_rc 0
expect_json '{"id":"01NEW","number":7,"title":"Reminder: Tonight check","schedule":"daily 17:00","enabled":true,"next":"2026-12-10T17:00","action":"questionnaire","prompt":"What does tonight look like?"}'
expect_text "$stubs/stdin.1" "---
schedule: \"daily 17:00\"
enabled: true
next: \"2026-12-10T17:00\"
action: questionnaire
prompt: \"What does tonight look like?\"
---

$ADD_TAIL
"
[ "$(cat "$stubs/calls")" = 'canvas create --title Reminder: Tonight check --body -' ] || fail "$case_name" "calls: $(cat "$stubs/calls")"

new_case add-daily-after
run add "Tonight check" "daily 17:00" notify "Eat" --now 2026-12-10T17:00:00Z
expect_rc 0
expect_json '{"id":"01NEW","number":7,"title":"Reminder: Tonight check","schedule":"daily 17:00","enabled":true,"next":"2026-12-11T17:00","action":"notify","prompt":"Eat"}'

new_case add-daily-month-end
run add "Late" "daily 07:30" notify "Eat" --now 2026-12-31T20:00:00Z
expect_rc 0
expect_json '{"id":"01NEW","number":7,"title":"Reminder: Late","schedule":"daily 07:30","enabled":true,"next":"2027-01-01T07:30","action":"notify","prompt":"Eat"}'

new_case add-once
run add "Oven" "once 2026-12-10T18:05" notify "Take it out" --now 2026-12-10T18:00:00Z
expect_rc 0
expect_json '{"id":"01NEW","number":7,"title":"Reminder: Oven","schedule":"once 2026-12-10T18:05","enabled":true,"next":"2026-12-10T18:05","action":"notify","prompt":"Take it out"}'
expect_text "$stubs/stdin.1" "---
schedule: \"once 2026-12-10T18:05\"
enabled: true
next: \"2026-12-10T18:05\"
action: notify
prompt: \"Take it out\"
---

$ADD_TAIL
"

new_case add-once-past
run add "Oven" "once 2026-12-10T18:00" notify "x" --now 2026-12-10T18:00:00Z
expect_rc 2
expect_err "reminders.sh: once time 2026-12-10T18:00 is not in the future"
expect_nocalls

new_case add-bad-schedule
run add "Oven" "weekly 10:00" notify "x"
expect_rc 2
expect_err "reminders.sh: schedule must be daily HH:MM or once YYYY-MM-DDTHH:MM, got 'weekly 10:00'"
expect_nocalls
for s in "daily 24:00" "daily 12:60" "daily 9:00" "once 2026-02-30T10:00" "once 2026-13-01T10:00" "once 2026-12-10"; do
  new_case "add-bad-schedule-$(printf %s "$s" | tr -c "a-zA-Z0-9\n" _)"
  run add "Oven" "$s" notify "x" --now 2026-01-01T00:00:00Z
  expect_rc 2
  expect_err "reminders.sh: schedule must be daily HH:MM or once YYYY-MM-DDTHH:MM, got '$s'"
  expect_nocalls
done

new_case add-bad-action
run add "Oven" "daily 10:00" shout "x"
expect_rc 2
expect_err "reminders.sh: action must be questionnaire or notify, got 'shout'"
expect_nocalls

long61=$(printf '%061d' 0)
new_case add-long-name
run add "$long61" "daily 10:00" notify "x"
expect_rc 2
expect_err "reminders.sh: name must be 1 to 60 characters on one line"
expect_nocalls

new_case add-empty-name
run add "" "daily 10:00" notify "x"
expect_rc 2
expect_err "reminders.sh: name must be 1 to 60 characters on one line"
expect_nocalls

new_case add-multiline-name
run add "a
b" "daily 10:00" notify "x"
expect_rc 2
expect_err "reminders.sh: name must be 1 to 60 characters on one line"
expect_nocalls

long201=$(printf '%0201d' 0)
new_case add-long-prompt
run add "Oven" "daily 10:00" notify "$long201"
expect_rc 2
expect_err "reminders.sh: prompt must be 1 to 200 characters on one line"
expect_nocalls

new_case usage
run add "Oven" "daily 10:00" notify
expect_rc 2
expect_err "reminders.sh: usage: reminders.sh [--channel <name>] add <name> <schedule> <action> <prompt> | tick [--now <time>]"
expect_nocalls
run bogus
expect_rc 2
expect_nocalls
run tick extra
expect_rc 2
expect_nocalls

new_case bad-now
run tick --now yesterday-ish
expect_rc 2
expect_err "reminders.sh: --now must be an ISO 8601 time, got 'yesterday-ish'"
expect_nocalls

new_case no-node
run_nonode tick
expect_rc 2
expect_err "reminders.sh: node is required"

new_case quote-roundtrip
run add "Quotes" "daily 17:00" notify 'Say "hi" \ now' --now 2026-12-10T10:00:00Z
expect_rc 0
expect_json '{"id":"01NEW","number":7,"title":"Reminder: Quotes","schedule":"daily 17:00","enabled":true,"next":"2026-12-10T17:00","action":"notify","prompt":"Say \"hi\" \\ now"}'
grep -qF 'prompt: "Say \"hi\" \\ now"' "$stubs/stdin.1" || fail "$case_name" "prompt not escaped in body"
cp "$stubs/stdin.1" "$dir/created.md"
set_list "c1|1|Reminder: Quotes"
fixture c1 1 "Reminder: Quotes" 1 "$(cat "$dir/created.md")"
run tick --now 2026-12-10T17:00:00Z
expect_rc 0
expect_json '{"now":"2026-12-10T17:00","due":[{"id":"c1","number":1,"title":"Reminder: Quotes","action":"notify","prompt":"Say \"hi\" \\ now","scheduled":"2026-12-10T17:00","next":"2026-12-11T17:00"}],"skipped":[],"errors":[],"nextInSeconds":86400}'

new_case channel
run --channel kitchen add "Oven" "daily 10:00" notify "x" --now 2026-12-10T09:00:00Z
expect_rc 0
[ "$(cat "$stubs/calls")" = '--channel kitchen canvas create --title Reminder: Oven --body -' ] || fail "$case_name" "create calls: $(cat "$stubs/calls")"
set_list "c1|1|Reminder: Oven"
fixture c1 1 "Reminder: Oven" 1 "$(rbody '"daily 10:00"' 'enabled: true
' '"2026-12-11T10:00"' notify '"x"')"
rm -f "$stubs/calls"
run --channel kitchen tick --now 2026-12-10T09:00:00Z
expect_rc 0
[ "$(sed -n 1p "$stubs/calls")" = '--channel kitchen canvas list' ] || fail "$case_name" "list call: $(sed -n 1p "$stubs/calls")"
[ "$(sed -n 2p "$stubs/calls")" = 'canvas get c1' ] || fail "$case_name" "get call: $(sed -n 2p "$stubs/calls")"

new_case tick-daily-due
set_list "c1|1|Reminder: Dinner"
orig=$(rbody '"daily 17:00"' 'enabled: true
' '"2026-12-10T17:00"' questionnaire '"What now?"')
fixture c1 1 "Reminder: Dinner" 4 "$orig"
run tick --now 2026-12-10T17:00:20Z
expect_rc 0
expect_json '{"now":"2026-12-10T17:00","due":[{"id":"c1","number":1,"title":"Reminder: Dinner","action":"questionnaire","prompt":"What now?","scheduled":"2026-12-10T17:00","next":"2026-12-11T17:00"}],"skipped":[],"errors":[],"nextInSeconds":86380}'
[ "$(sed -n 3p "$stubs/calls")" = 'canvas update c1 --body - --base-version 4' ] || fail "$case_name" "update call: $(sed -n 3p "$stubs/calls")"
expect_text "$stubs/stdin.3" "$(printf '%s' "$orig" | sed 's/^next: .*/next: "2026-12-11T17:00"/')"

new_case tick-once-due
set_list "c1|1|Reminder: Oven"
orig=$(rbody '"once 2026-12-10T18:05"' 'enabled: true
' '"2026-12-10T18:05"' notify '"Out"')
fixture c1 1 "Reminder: Oven" 2 "$orig"
run tick --now 2026-12-10T18:10:00Z
expect_rc 0
expect_json '{"now":"2026-12-10T18:10","due":[{"id":"c1","number":1,"title":"Reminder: Oven","action":"notify","prompt":"Out","scheduled":"2026-12-10T18:05","next":null}],"skipped":[],"errors":[],"nextInSeconds":null}'
expect_text "$stubs/stdin.3" "$(printf '%s' "$orig" | sed 's/^enabled: true/enabled: false/')"

new_case tick-once-no-enabled-line
set_list "c1|1|Reminder: Oven"
orig=$(rbody '"once 2026-12-10T18:05"' '' '"2026-12-10T18:05"' notify '"Out"')
fixture c1 1 "Reminder: Oven" 2 "$orig"
run tick --now 2026-12-10T18:05:00Z
expect_rc 0
expect_json '{"now":"2026-12-10T18:05","due":[{"id":"c1","number":1,"title":"Reminder: Oven","action":"notify","prompt":"Out","scheduled":"2026-12-10T18:05","next":null}],"skipped":[],"errors":[],"nextInSeconds":null}'
expect_text "$stubs/stdin.3" "---
schedule: \"once 2026-12-10T18:05\"
next: \"2026-12-10T18:05\"
action: notify
prompt: \"Out\"
enabled: false
---

Some text.
More text."

new_case tick-skipped
set_list "c1|1|Reminder: Dinner"
orig=$(rbody '"daily 17:00"' 'enabled: true
' '"2026-12-10T17:00"' notify '"Eat"')
fixture c1 1 "Reminder: Dinner" 4 "$orig"
run tick --now 2026-12-10T18:01:00Z
expect_rc 0
expect_json '{"now":"2026-12-10T18:01","due":[],"skipped":[{"id":"c1","number":1,"title":"Reminder: Dinner","action":"notify","prompt":"Eat","scheduled":"2026-12-10T17:00","next":"2026-12-11T17:00"}],"errors":[],"nextInSeconds":82740}'
[ "$(call_count 'canvas update c1 --body - --base-version 4')" -eq 1 ] || fail "$case_name" "no update"

new_case tick-60-minutes-late-is-due
set_list "c1|1|Reminder: Dinner"
fixture c1 1 "Reminder: Dinner" 4 "$(rbody '"daily 17:00"' '' '"2026-12-10T17:00"' notify '"Eat"')"
run tick --now 2026-12-10T18:00:00Z
expect_rc 0
node -e 'const o = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")); process.exit(o.due.length === 1 && o.skipped.length === 0 ? 0 : 1)' "$dir/out" || fail "$case_name" "60 minutes late must be due"

new_case tick-future-and-disabled
set_list "c1|1|Reminder: Later" "c2|2|Reminder: Paused" "c3|3|Reminder: Sooner"
fixture c1 1 "Reminder: Later" 1 "$(rbody '"daily 17:00"' '' '"2026-12-10T17:00"' notify '"a"')"
fixture c2 2 "Reminder: Paused" 1 "$(rbody '"daily 08:00"' 'enabled: false
' '"2026-12-10T08:00"' notify '"b"')"
fixture c3 3 "Reminder: Sooner" 1 "$(rbody '"once 2026-12-10T12:30"' 'enabled: true
' '"2026-12-10T12:30"' notify '"c"')"
run tick --now 2026-12-10T12:00:00Z
expect_rc 0
expect_json '{"now":"2026-12-10T12:00","due":[],"skipped":[],"errors":[],"nextInSeconds":1800}'
[ "$(call_count 'canvas update')" -eq 0 ] || fail "$case_name" "unexpected update"

new_case tick-prefix
set_list "c1|1|Shopping list" "c2|2|reminder: lower" "c3|3|Reminder: Real"
fixture c3 3 "Reminder: Real" 1 "$(rbody '"daily 17:00"' '' '"2026-12-10T17:00"' notify '"a"')"
run tick --now 2026-12-10T12:00:00Z
expect_rc 0
expect_json '{"now":"2026-12-10T12:00","due":[],"skipped":[],"errors":[],"nextInSeconds":18000}'
[ "$(call_count 'canvas get')" -eq 1 ] || fail "$case_name" "got other canvases"
[ "$(call_count 'canvas get c3')" -eq 1 ] || fail "$case_name" "did not get c3"

new_case tick-empty
set_list
run tick --now 2026-12-10T12:00:00Z
expect_rc 0
expect_json '{"now":"2026-12-10T12:00","due":[],"skipped":[],"errors":[],"nextInSeconds":null}'

new_case tick-errors
set_list "c1|1|Reminder: Plain" "c2|2|Reminder: BadNext" "c3|3|Reminder: Good" "c4|4|Reminder: BadAction"
fixture c1 1 "Reminder: Plain" 1 "Just text"
fixture c2 2 "Reminder: BadNext" 1 "$(rbody '"daily 17:00"' '' '"tomorrow"' notify '"a"')"
fixture c3 3 "Reminder: Good" 1 "$(rbody '"daily 17:00"' '' '"2026-12-10T17:00"' notify '"a"')"
fixture c4 4 "Reminder: BadAction" 1 "$(rbody '"daily 17:00"' '' '"2026-12-10T17:00"' shout '"a"')"
run tick --now 2026-12-10T17:00:00Z
expect_rc 0
expect_json '{"now":"2026-12-10T17:00","due":[{"id":"c3","number":3,"title":"Reminder: Good","action":"notify","prompt":"a","scheduled":"2026-12-10T17:00","next":"2026-12-11T17:00"}],"skipped":[],"errors":[{"id":"c1","number":1,"title":"Reminder: Plain","problem":"no frontmatter"},{"id":"c2","number":2,"title":"Reminder: BadNext","problem":"next must be YYYY-MM-DDTHH:MM"},{"id":"c4","number":4,"title":"Reminder: BadAction","problem":"action must be questionnaire or notify"}],"nextInSeconds":86400}'
[ "$(call_count 'canvas update')" -eq 1 ] || fail "$case_name" "only the good canvas may be updated"

new_case tick-conflict-once
set_list "c1|1|Reminder: Dinner"
orig=$(rbody '"daily 17:00"' '' '"2026-12-10T17:00"' notify '"a"')
fixture c1 1 "Reminder: Dinner" 4 "$orig"
fixture_fresh=$(rbody '"daily 17:00"' '' '"2026-12-10T17:00"' notify '"a"')
printf '%s' "$fixture_fresh
Owner added line" > "$dir/fresh.tmp"
node -e '
const fs = require("fs");
fs.writeFileSync(process.argv[1], JSON.stringify({ id: "c1", number: 1, title: "Reminder: Dinner", body: fs.readFileSync(process.argv[2], "utf8"), version: 5 }));
' "$stubs/get-c1.2.json" "$dir/fresh.tmp"
printf '1' > "$stubs/update.fail"
run tick --now 2026-12-10T17:00:00Z
expect_rc 0
[ "$(call_count 'canvas get c1')" -eq 2 ] || fail "$case_name" "expected a fresh get"
[ "$(call_count 'canvas update c1 --body - --base-version 4')" -eq 1 ] || fail "$case_name" "first update"
[ "$(call_count 'canvas update c1 --body - --base-version 5')" -eq 1 ] || fail "$case_name" "second update with the fresh version"
grep -q 'Owner added line' "$stubs/stdin.5" || fail "$case_name" "fresh body lost"
node -e 'const o = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")); process.exit(o.due.length === 1 && o.errors.length === 0 ? 0 : 1)' "$dir/out" || fail "$case_name" "must be due after retry"

new_case tick-conflict-three
set_list "c1|1|Reminder: Dinner" "c2|2|Reminder: Other"
fixture c1 1 "Reminder: Dinner" 4 "$(rbody '"daily 17:00"' '' '"2026-12-10T17:00"' notify '"a"')"
fixture c2 2 "Reminder: Other" 1 "$(rbody '"daily 16:30"' '' '"2026-12-10T16:30"' notify '"b"')"
printf '3' > "$stubs/update.fail"
run tick --now 2026-12-10T17:00:00Z
expect_rc 0
expect_json '{"now":"2026-12-10T17:00","due":[{"id":"c2","number":2,"title":"Reminder: Other","action":"notify","prompt":"b","scheduled":"2026-12-10T16:30","next":"2026-12-11T16:30"}],"skipped":[],"errors":[{"id":"c1","number":1,"title":"Reminder: Dinner","problem":"conflict after 3 attempts"}],"nextInSeconds":84600}'
[ "$(call_count 'canvas update c1')" -eq 3 ] || fail "$case_name" "expected exactly 3 updates of c1, got $(call_count 'canvas update c1')"
[ "$(call_count 'canvas get c1')" -eq 3 ] || fail "$case_name" "expected 3 gets of c1"

new_case tick-update-fails
set_list "c1|1|Reminder: Dinner"
fixture c1 1 "Reminder: Dinner" 4 "$(rbody '"daily 17:00"' '' '"2026-12-10T17:00"' notify '"a"')"
printf '5' > "$stubs/update.rc"
run tick --now 2026-12-10T17:00:00Z
expect_rc 0
expect_json '{"now":"2026-12-10T17:00","due":[],"skipped":[],"errors":[{"id":"c1","number":1,"title":"Reminder: Dinner","problem":"agent-view canvas update failed with exit 5"}],"nextInSeconds":null}'

new_case tick-list-fails
printf '1' > "$stubs/list.rc"
run tick
expect_rc 1
grep -q 'NETWORK_ERROR' "$dir/err" || fail "$case_name" "stub stderr not passed through"
grep -q 'reminders.sh: agent-view canvas list failed with exit 1' "$dir/err" || fail "$case_name" "failure line missing"
[ ! -s "$dir/out" ] || fail "$case_name" "stdout must be empty"

echo "reminders.test.sh: OK"
