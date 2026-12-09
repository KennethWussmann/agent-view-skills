#!/bin/sh
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd)
script="$repo/scripts/check-templates.sh"
base="$repo/.cache/tests/check-templates"
rm -rf "$base"
mkdir -p "$base/empty"

fail() {
  echo "FAIL: $1: $2"
  exit 1
}

fixture() {
  root="$base/$1"
  rm -rf "${root:?}"
  mkdir -p "$root/skills/s/assets/widgets" "$root/skills/s/assets/questionnaires"
  echo '{}' > "$root/skills/s/assets/widgets/a.json"
  echo '{}' > "$root/skills/s/assets/questionnaires/q.json"
}

stub() {
  mkdir -p "$base/stub"
  rm -f "$base/calls"
  {
    echo '#!/bin/sh'
    echo 'echo "$*" >> "'"$base"'/calls"'
    echo 'for a in "$@"; do'
    echo '  case "$a" in'
    echo '    *bad.json) echo "widget is broken" >&2; exit 2 ;;'
    echo '  esac'
    echo 'done'
    echo 'exit 1'
  } > "$base/stub/agent-view"
  chmod +x "$base/stub/agent-view"
}

run() {
  rc=0
  PATH="$1:/usr/bin:/bin" sh "$script" "$root" > "$base/out" 2> "$base/err" || rc=$?
}

fixture skipped
run "$base/empty"
[ "$rc" -eq 0 ] || fail "skipped" "exit $rc"
grep -Fx "check-templates: skipped, agent-view CLI not found" "$base/out" > /dev/null || fail "skipped" "got: $(cat "$base/out")"

fixture pass
stub
run "$base/stub"
[ "$rc" -eq 0 ] || fail "pass" "exit $rc, stderr: $(cat "$base/err")"
grep -Fx "check-templates: OK, 2 templates" "$base/out" > /dev/null || fail "pass" "got: $(cat "$base/out")"
grep -Fx -- "--url http://127.0.0.1:9 --token avt_template_check widget set 01JD0000000000000000000000 $root/skills/s/assets/widgets/a.json" "$base/calls" > /dev/null || fail "args" "widget: $(cat "$base/calls")"
grep -Fx -- "--url http://127.0.0.1:9 --token avt_template_check questionnaire post $root/skills/s/assets/questionnaires/q.json --reply 01JD0000000000000000000000" "$base/calls" > /dev/null || fail "args" "questionnaire: $(cat "$base/calls")"

fixture problem
echo '{}' > "$root/skills/s/assets/widgets/bad.json"
stub
run "$base/stub"
[ "$rc" -eq 1 ] || fail "problem" "exit $rc, want 1"
grep -Fx "skills/s/assets/widgets/bad.json: widget is broken" "$base/err" > /dev/null || fail "problem" "got: $(cat "$base/err")"
grep -Fx "check-templates: 1 problems" "$base/err" > /dev/null || fail "problem" "got: $(cat "$base/err")"

fixture none
rm -rf "${root:?}/skills"
stub
run "$base/stub"
[ "$rc" -eq 0 ] || fail "none" "exit $rc"
grep -Fx "check-templates: OK, 0 templates" "$base/out" > /dev/null || fail "none" "got: $(cat "$base/out")"
