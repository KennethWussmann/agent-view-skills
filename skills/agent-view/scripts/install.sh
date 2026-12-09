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
  echo "install.sh: AGENT_VIEW_URL is not set, ask the owner for the agent-view URL and export it" >&2
  exit 2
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
