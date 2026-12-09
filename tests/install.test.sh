#!/bin/sh
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd)
installer="$repo/skills/agent-view/scripts/install.sh"
base="$repo/.cache/tests/install"
rm -rf "$base"
mkdir -p "$base"

fail() {
  echo "FAIL: $1: $2"
  exit 1
}

setup() {
  stubs="$base/$1/stubs"
  calls="$base/$1/calls"
  rm -rf "${base:?}/$1"
  mkdir -p "$stubs"
  : > "$calls"
}

stub_cli() {
  printf '#!/bin/sh\necho "agent-view 1.2.3"\n' > "$stubs/agent-view"
  chmod +x "$stubs/agent-view"
}

stub_curl() {
  cat > "$stubs/curl" <<STUB
#!/bin/sh
echo "\$*" >> "$calls"
$1
STUB
  chmod +x "$stubs/curl"
}

run() {
  rc=0
  PATH="$stubs${stub_path-:/usr/bin:/bin}" AGENT_VIEW_TOKEN=avt_secret_test "$@" > "$base/out" 2> "$base/err" || rc=$?
  if grep -F avt_secret_test "$base/out" "$base/err" > /dev/null; then
    fail "$case_name" "token appeared in output"
  fi
}

check_rc() {
  [ "$rc" -eq "$1" ] || fail "$case_name" "exit $rc, expected $1, stderr: $(cat "$base/err")"
}

check_err() {
  [ "$(cat "$base/err")" = "$1" ] || fail "$case_name" "stderr '$(cat "$base/err")', expected '$1'"
}

installer_ok='echo "installer ran"'

case_name="installed"
setup installed
stub_cli
stub_curl "$installer_ok"
AGENT_VIEW_URL=https://x.example run sh "$installer"
check_rc 0
[ "$(cat "$base/out")" = "agent-view is already installed: $stubs/agent-view (agent-view 1.2.3)" ] || fail "$case_name" "stdout: $(cat "$base/out")"
[ ! -s "$calls" ] || fail "$case_name" "download happened"

case_name="update"
setup update
stub_cli
stub_curl "echo 'echo installer ran'"
AGENT_VIEW_URL=https://x.example run sh "$installer" --update
check_rc 0
grep -Fx "installer ran" "$base/out" > /dev/null || fail "$case_name" "installer output missing: $(cat "$base/out")"
grep -Fx -e "-fsSL https://x.example/cli/install.sh" "$calls" > /dev/null || fail "$case_name" "curl call: $(cat "$calls")"

case_name="fresh install"
setup fresh
stub_curl "echo 'echo installer ran'"
AGENT_VIEW_URL=http://x.example run sh "$installer"
check_rc 0
grep -Fx "installer ran" "$base/out" > /dev/null || fail "$case_name" "installer output missing"

case_name="unset url"
setup unset
stub_curl "$installer_ok"
run env -u AGENT_VIEW_URL sh "$installer"
check_rc 2
check_err "install.sh: AGENT_VIEW_URL is not set, ask the owner for the agent-view URL and export it"

case_name="empty url"
setup empty
stub_curl "$installer_ok"
AGENT_VIEW_URL='' run sh "$installer"
check_rc 2
check_err "install.sh: AGENT_VIEW_URL is not set, ask the owner for the agent-view URL and export it"

case_name="url without scheme"
setup scheme
stub_curl "$installer_ok"
AGENT_VIEW_URL=x.example run sh "$installer"
check_rc 2
check_err "install.sh: AGENT_VIEW_URL must start with http:// or https://"
[ ! -s "$calls" ] || fail "$case_name" "download happened"

case_name="trailing slashes"
setup slash
stub_curl "echo 'echo installer ran'"
AGENT_VIEW_URL=https://x.example// run sh "$installer"
check_rc 0
grep -Fx -e "-fsSL https://x.example/cli/install.sh" "$calls" > /dev/null || fail "$case_name" "curl call: $(cat "$calls")"

case_name="failing download"
setup download
stub_curl "echo 'curl: boom' >&2; exit 22"
AGENT_VIEW_URL=https://x.example run sh "$installer"
check_rc 1
grep -Fx "install.sh: download of https://x.example/cli/install.sh failed" "$base/err" > /dev/null || fail "$case_name" "stderr: $(cat "$base/err")"

case_name="failing installer"
setup failing
stub_curl "echo 'exit 7'"
AGENT_VIEW_URL=https://x.example run sh "$installer"
check_rc 1
grep -Fx "install.sh: the agent-view installer failed" "$base/err" > /dev/null || fail "$case_name" "stderr: $(cat "$base/err")"

case_name="no curl or wget"
setup nofetch
stub_path='' AGENT_VIEW_URL=https://x.example run /bin/sh "$installer"
check_rc 1
check_err "install.sh: curl or wget is required"

case_name="unknown argument"
setup unknown
stub_cli
AGENT_VIEW_URL=https://x.example run sh "$installer" --bogus
check_rc 2
check_err "install.sh: unknown argument '--bogus', usage: install.sh [--update]"

echo "install: OK"
