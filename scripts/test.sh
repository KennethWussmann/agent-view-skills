#!/bin/sh
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
passed=0
failed=0

for t in "$root"/tests/*.test.sh; do
  [ -e "$t" ] || continue
  name=tests/$(basename "$t")
  if out=$(sh "$t" 2>&1); then
    echo "PASS $name"
    passed=$((passed + 1))
  else
    echo "FAIL $name"
    printf '%s\n' "$out"
    failed=$((failed + 1))
  fi
done

echo "test: $passed passed, $failed failed"
[ "$failed" -eq 0 ]
