#!/bin/sh
set -eu

update=0
for arg in "$@"; do
  case "$arg" in
    --update) update=1 ;;
    *)
      echo "install.sh: unknown argument '$arg', usage: install.sh [--update]" >&2
      exit 2
      ;;
  esac
done

if [ "$update" -eq 0 ] && cli=$(command -v agent-view 2>/dev/null); then
  echo "agent-view is already installed: $cli ($(agent-view --version))"
  exit 0
fi

url=${AGENT_VIEW_URL:-}
if [ -z "$url" ]; then
  if ! command -v npm >/dev/null 2>&1; then
    echo "install.sh: npm is required to install the agent-view CLI with a server, install Node.js 24 or newer with npm, or export AGENT_VIEW_URL of an existing agent-view server" >&2
    exit 1
  fi
  if ! npm install -g @agent-view/cli@latest; then
    echo "install.sh: npm install -g @agent-view/cli@latest failed" >&2
    exit 1
  fi
  prefix=$(npm prefix -g)
  echo "Installed @agent-view/cli with npm into $prefix/bin"
  case ":$PATH:" in
    *":$prefix/bin:"*) ;;
    *) echo "Add $prefix/bin to your PATH to run agent-view" ;;
  esac
  exit 0
fi
case "$url" in
  http://* | https://*) ;;
  *)
    echo "install.sh: AGENT_VIEW_URL must start with http:// or https://" >&2
    exit 2
    ;;
esac
while :; do
  case "$url" in
    */) url=${url%/} ;;
    *) break ;;
  esac
done

target="$url/cli/install.sh"
if command -v curl >/dev/null 2>&1; then
  script=$(curl -fsSL "$target") || {
    echo "install.sh: download of $target failed" >&2
    exit 1
  }
elif command -v wget >/dev/null 2>&1; then
  script=$(wget -qO- "$target") || {
    echo "install.sh: download of $target failed" >&2
    exit 1
  }
else
  echo "install.sh: curl or wget is required" >&2
  exit 1
fi

if ! printf '%s\n' "$script" | sh; then
  echo "install.sh: the agent-view installer failed" >&2
  exit 1
fi
