#!/bin/sh
set -eu

root=${1:-$(cd "$(dirname "$0")/.." && pwd)}
root=${root%/}

if ! command -v agent-view >/dev/null 2>&1; then
  echo "check-templates: skipped, agent-view CLI not found"
  exit 0
fi

mkdir -p "$root/.cache"
list="$root/.cache/check-templates.$$.list"
err="$root/.cache/check-templates.$$.err"
trap 'rm -f "$list" "$err"' EXIT

for f in "$root"/skills/*/assets/widgets/*.json; do
  [ -f "$f" ] && printf 'widget\t%s\n' "$f"
done > "$list" || true
for f in "$root"/skills/*/assets/questionnaires/*.json; do
  [ -f "$f" ] && printf 'questionnaire\t%s\n' "$f"
done >> "$list" || true

tab=$(printf '\t')
count=0
problems=0
while IFS="$tab" read -r kind file; do
  [ -n "$file" ] || continue
  count=$((count + 1))
  rc=0
  if [ "$kind" = widget ]; then
    agent-view --url http://127.0.0.1:9 --token avt_template_check widget set 01JD0000000000000000000000 "$file" > /dev/null 2> "$err" || rc=$?
  else
    agent-view --url http://127.0.0.1:9 --token avt_template_check questionnaire post "$file" --reply 01JD0000000000000000000000 > /dev/null 2> "$err" || rc=$?
  fi
  if [ "$rc" -eq 2 ]; then
    problems=$((problems + 1))
    printf '%s: %s\n' "${file#"$root"/}" "$(cat "$err")" >&2
  fi
done < "$list"

if [ "$problems" -gt 0 ]; then
  echo "check-templates: $problems problems" >&2
  exit 1
fi
echo "check-templates: OK, $count templates"
