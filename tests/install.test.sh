#!/bin/sh
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd)
installer="$repo/skills/agent-view/scripts/install.sh"
base="$repo/.cache/tests/install"
rm -rf "$base"
mkdir -p "$base"

tools="$base/tools"
mkdir -p "$tools"
for tool in sh cat grep env; do
  src=$(command -v "$tool")
  ln -s "$src" "$tools/$tool"
done
shbin=$(command -v sh)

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
  prefix="$base/$1/prefix"
}

stub_npm() {
  cat > "$stubs/npm" <<STUB
#!/bin/sh
echo "\$*" >> "$calls"
if [ "\$1" = "prefix" ]; then
  echo "$prefix"
  exit 0
fi
$1
STUB
  chmod +x "$stubs/npm"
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
  PATH="$stubs:$tools${extra_path-}" AGENT_VIEW_TOKEN=avt_secret_test "$@" > "$base/out" 2> "$base/err" || rc=$?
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
AGENT_VIEW_URL=https://x.example run "$shbin" "$installer"
check_rc 0
[ "$(cat "$base/out")" = "agent-view is already installed: $stubs/agent-view (agent-view 1.2.3)" ] || fail "$case_name" "stdout: $(cat "$base/out")"
[ ! -s "$calls" ] || fail "$case_name" "download happened"

case_name="update"
setup update
stub_cli
stub_curl "echo 'echo installer ran'"
AGENT_VIEW_URL=https://x.example run "$shbin" "$installer" --update
check_rc 0
grep -Fx "installer ran" "$base/out" > /dev/null || fail "$case_name" "installer output missing: $(cat "$base/out")"
grep -Fx -e "-fsSL https://x.example/cli/install.sh" "$calls" > /dev/null || fail "$case_name" "curl call: $(cat "$calls")"

case_name="fresh install"
setup fresh
stub_curl "echo 'echo installer ran'"
AGENT_VIEW_URL=http://x.example run "$shbin" "$installer"
check_rc 0
grep -Fx "installer ran" "$base/out" > /dev/null || fail "$case_name" "installer output missing"

case_name="url without scheme"
setup scheme
stub_curl "$installer_ok"
AGENT_VIEW_URL=x.example run "$shbin" "$installer"
check_rc 2
check_err "install.sh: AGENT_VIEW_URL must start with http:// or https://"
[ ! -s "$calls" ] || fail "$case_name" "download happened"

case_name="trailing slashes"
setup slash
stub_curl "echo 'echo installer ran'"
AGENT_VIEW_URL=https://x.example// run "$shbin" "$installer"
check_rc 0
grep -Fx -e "-fsSL https://x.example/cli/install.sh" "$calls" > /dev/null || fail "$case_name" "curl call: $(cat "$calls")"

case_name="failing download"
setup download
stub_curl "echo 'curl: boom' >&2; exit 22"
AGENT_VIEW_URL=https://x.example run "$shbin" "$installer"
check_rc 1
grep -Fx "install.sh: download of https://x.example/cli/install.sh failed" "$base/err" > /dev/null || fail "$case_name" "stderr: $(cat "$base/err")"

case_name="failing installer"
setup failing
stub_curl "echo 'exit 7'"
AGENT_VIEW_URL=https://x.example run "$shbin" "$installer"
check_rc 1
grep -Fx "install.sh: the agent-view installer failed" "$base/err" > /dev/null || fail "$case_name" "stderr: $(cat "$base/err")"

case_name="no curl or wget"
setup nofetch
AGENT_VIEW_URL=https://x.example run "$shbin" "$installer"
check_rc 1
check_err "install.sh: curl or wget is required"

case_name="npm installed"
setup npminstalled
stub_cli
stub_npm "exit 0"
run env -u AGENT_VIEW_URL "$shbin" "$installer"
check_rc 0
[ "$(cat "$base/out")" = "agent-view is already installed: $stubs/agent-view (agent-view 1.2.3)" ] || fail "$case_name" "stdout: $(cat "$base/out")"
[ ! -s "$calls" ] || fail "$case_name" "npm called"

case_name="empty url installed"
setup emptyinstalled
stub_cli
stub_npm "exit 0"
AGENT_VIEW_URL='' run "$shbin" "$installer"
check_rc 0
[ ! -s "$calls" ] || fail "$case_name" "npm called"

case_name="npm fresh"
setup npmfresh
stub_npm "echo 'npm ran'"
run env -u AGENT_VIEW_URL "$shbin" "$installer"
check_rc 0
[ "$(cat "$calls")" = "install -g @agent-view/cli@latest
prefix -g" ] || fail "$case_name" "npm calls: $(cat "$calls")"
grep -Fx "npm ran" "$base/out" > /dev/null || fail "$case_name" "npm output missing"
grep -Fx "Installed @agent-view/cli with npm into $prefix/bin" "$base/out" > /dev/null || fail "$case_name" "stdout: $(cat "$base/out")"
grep -Fx "Add $prefix/bin to your PATH to run agent-view" "$base/out" > /dev/null || fail "$case_name" "PATH hint missing"

case_name="npm empty url"
setup npmempty
stub_npm "exit 0"
AGENT_VIEW_URL='' run "$shbin" "$installer"
check_rc 0
npm_installs=$(grep -c -Fx "install -g @agent-view/cli@latest" "$calls" || true)
[ "$npm_installs" -eq 1 ] || fail "$case_name" "npm calls: $(cat "$calls")"

case_name="npm update"
setup npmupdate
stub_cli
stub_npm "exit 0"
run env -u AGENT_VIEW_URL "$shbin" "$installer" --update
check_rc 0
grep -Fx "install -g @agent-view/cli@latest" "$calls" > /dev/null || fail "$case_name" "npm calls: $(cat "$calls")"
grep -Fx "Installed @agent-view/cli with npm into $prefix/bin" "$base/out" > /dev/null || fail "$case_name" "stdout: $(cat "$base/out")"

case_name="npm prefix on path"
setup npmpath
stub_npm "exit 0"
extra_path=":$prefix/bin" run env -u AGENT_VIEW_URL "$shbin" "$installer"
check_rc 0
[ "$(cat "$base/out")" = "Installed @agent-view/cli with npm into $prefix/bin" ] || fail "$case_name" "stdout: $(cat "$base/out")"

case_name="npm missing"
setup npmmissing
run env -u AGENT_VIEW_URL "$shbin" "$installer"
check_rc 1
check_err "install.sh: npm is required to install the agent-view CLI with a server, install Node.js 24 or newer with npm, or export AGENT_VIEW_URL of an existing agent-view server"
[ ! -s "$calls" ] || fail "$case_name" "something was called"

case_name="npm failing"
setup npmfailing
stub_npm "echo 'npm: boom' >&2; exit 1"
run env -u AGENT_VIEW_URL "$shbin" "$installer"
check_rc 1
grep -Fx "install.sh: npm install -g @agent-view/cli@latest failed" "$base/err" > /dev/null || fail "$case_name" "stderr: $(cat "$base/err")"
[ "$(cat "$calls")" = "install -g @agent-view/cli@latest" ] || fail "$case_name" "npm calls: $(cat "$calls")"

case_name="unknown argument"
setup unknown
stub_cli
AGENT_VIEW_URL=https://x.example run "$shbin" "$installer" --bogus
check_rc 2
check_err "install.sh: unknown argument '--bogus', usage: install.sh [--update]"

echo "install: OK"
