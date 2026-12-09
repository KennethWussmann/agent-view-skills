#!/bin/sh
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd)
validator="$repo/scripts/validate-skills.sh"
base="$repo/.cache/tests/validate-skills"
rm -rf "$base"
mkdir -p "$base"

fail() {
  echo "FAIL: $1: $2"
  exit 1
}

fixture() {
  root="$base/$1"
  rm -rf "${root:?}"
  mkdir -p "$root/skills"
}

skill() {
  mkdir -p "$root/skills/$1"
  printf -- '---\nname: %s\ndescription: A fixture skill\n---\n\nBody\n' "$1" > "$root/skills/$1/SKILL.md"
}

repeat() {
  awk -v c="$1" -v n="$2" 'BEGIN { for (i = 0; i < n; i++) printf "%s", c }'
}

run() {
  rc=0
  sh "$validator" "$root" > "$base/out" 2> "$base/err" || rc=$?
}

expect_ok() {
  run
  [ "$rc" -eq 0 ] || fail "$1" "exit $rc, stderr: $(cat "$base/err")"
  grep -Fx "$2" "$base/out" > /dev/null || fail "$1" "missing result line '$2', got: $(cat "$base/out")"
}

expect_problem() {
  run
  [ "$rc" -eq 1 ] || fail "$1" "exit $rc, want 1"
  grep -Fx "$2" "$base/err" > /dev/null || fail "$1" "missing line '$2', got: $(cat "$base/err")"
  grep -Fx "validate-skills: 1 problems" "$base/err" > /dev/null || fail "$1" "want exactly 1 problem, got: $(cat "$base/err")"
}

run_repo() {
  rc=0
  sh "$validator" > "$base/out" 2> "$base/err" || rc=$?
  [ "$rc" -eq 0 ] || fail "repository" "exit $rc, stderr: $(cat "$base/err")"
  grep -Eqx 'validate-skills: OK, [0-9]+ skills, [0-9]+ Markdown files' "$base/out" || fail "repository" "unexpected output: $(cat "$base/out")"
}

run_repo

fixture valid
skill alpha
expect_ok "valid skill" "validate-skills: OK, 1 skills, 1 Markdown files"

fixture quoted
mkdir -p "$root/skills/alpha"
printf -- '---\nname: "alpha"\ndescription: '"'"'Quoted text'"'"'\nlicense: MIT\nmetadata:\n  a: b\n---\n' > "$root/skills/alpha/SKILL.md"
expect_ok "quoted values and extra keys" "validate-skills: OK, 1 skills, 1 Markdown files"

fixture no-skills
expect_ok "no skills" "validate-skills: OK, 0 skills, 0 Markdown files"

fixture missing-skill-md
mkdir -p "$root/skills/alpha"
expect_problem "missing SKILL.md" "skills/alpha/SKILL.md: missing SKILL.md"

fixture file-in-skills
skill alpha
echo x > "$root/skills/notes.txt"
expect_problem "file in skills" "skills/notes.txt: only skill directories belong in skills/"

fixture no-opening
mkdir -p "$root/skills/alpha"
printf 'name: alpha\ndescription: x\n---\n' > "$root/skills/alpha/SKILL.md"
expect_problem "no opening fence" "skills/alpha/SKILL.md: frontmatter must start on line 1 with ---"

fixture no-closing
mkdir -p "$root/skills/alpha"
printf -- '---\nname: alpha\ndescription: x\n' > "$root/skills/alpha/SKILL.md"
expect_problem "no closing fence" "skills/alpha/SKILL.md: frontmatter is not closed with ---"

fixture no-name
mkdir -p "$root/skills/alpha"
printf -- '---\ndescription: x\n---\n' > "$root/skills/alpha/SKILL.md"
expect_problem "no name" "skills/alpha/SKILL.md: name is missing"

fixture upper-name
skill Alpha
expect_problem "upper case name" "skills/Alpha/SKILL.md: name 'Alpha' must be 1 to 64 characters of a-z, 0-9 and single hyphens inside"

fixture double-hyphen
skill a--b
expect_problem "double hyphen name" "skills/a--b/SKILL.md: name 'a--b' must be 1 to 64 characters of a-z, 0-9 and single hyphens inside"

fixture long-name
long=$(repeat a 65)
skill "$long"
expect_problem "65 character name" "skills/$long/SKILL.md: name '$long' must be 1 to 64 characters of a-z, 0-9 and single hyphens inside"

fixture name-64
long=$(repeat a 64)
skill "$long"
expect_ok "64 character name" "validate-skills: OK, 1 skills, 1 Markdown files"

fixture name-mismatch
mkdir -p "$root/skills/bar"
printf -- '---\nname: foo\ndescription: x\n---\n' > "$root/skills/bar/SKILL.md"
expect_problem "name differs from directory" "skills/bar/SKILL.md: name 'foo' must equal the directory name 'bar'"

fixture no-description
mkdir -p "$root/skills/alpha"
printf -- '---\nname: alpha\n---\n' > "$root/skills/alpha/SKILL.md"
expect_problem "no description" "skills/alpha/SKILL.md: description is missing"

fixture long-description
mkdir -p "$root/skills/alpha"
printf -- '---\nname: alpha\ndescription: %s\n---\n' "$(repeat d 1025)" > "$root/skills/alpha/SKILL.md"
expect_problem "1025 character description" "skills/alpha/SKILL.md: description has 1025 characters, at most 1024"

fixture description-1024
mkdir -p "$root/skills/alpha"
printf -- '---\nname: alpha\ndescription: %s\n---\n' "$(repeat d 1024)" > "$root/skills/alpha/SKILL.md"
expect_ok "1024 character description" "validate-skills: OK, 1 skills, 1 Markdown files"

fixture lines-500
mkdir -p "$root/skills/alpha"
{
  printf -- '---\nname: alpha\ndescription: x\n---\n'
  awk 'BEGIN { for (i = 5; i <= 500; i++) print "line" }'
} > "$root/skills/alpha/SKILL.md"
expect_problem "500 line SKILL.md" "skills/alpha/SKILL.md: SKILL.md has 500 lines, must be fewer than 500"

fixture lines-499
mkdir -p "$root/skills/alpha"
{
  printf -- '---\nname: alpha\ndescription: x\n---\n'
  awk 'BEGIN { for (i = 5; i <= 499; i++) print "line" }'
} > "$root/skills/alpha/SKILL.md"
expect_ok "499 line SKILL.md" "validate-skills: OK, 1 skills, 1 Markdown files"

fixture invalid-json
skill alpha
mkdir -p "$root/skills/alpha/assets"
printf '{' > "$root/skills/alpha/assets/t.json"
run
[ "$rc" -eq 1 ] || fail "invalid JSON" "exit $rc, want 1"
grep -F "skills/alpha/assets/t.json: invalid JSON (" "$base/err" > /dev/null || fail "invalid JSON" "missing problem line, got: $(cat "$base/err")"
grep -Fx "validate-skills: 1 problems" "$base/err" > /dev/null || fail "invalid JSON" "want exactly 1 problem"

fixture invalid-package-json
printf '{' > "$root/package.json"
run
[ "$rc" -eq 1 ] || fail "invalid package.json" "exit $rc, want 1"
grep -F "package.json: invalid JSON (" "$base/err" > /dev/null || fail "invalid package.json" "missing problem line"

fixture valid-json
skill alpha
mkdir -p "$root/skills/alpha/assets"
printf '{"a": 1}\n' > "$root/skills/alpha/assets/t.json"
printf '{"name": "x"}\n' > "$root/package.json"
expect_ok "valid JSON" "validate-skills: OK, 1 skills, 1 Markdown files"

fixture dead-link
printf 'text\n\n[x](missing.md)\n' > "$root/README.md"
expect_problem "dead link" "README.md:3: dead link 'missing.md'"

fixture absolute-link
printf '[x](/etc/passwd)\n' > "$root/README.md"
expect_problem "absolute link" "README.md:1: link '/etc/passwd' must be relative"

fixture dead-link-in-skill
skill alpha
mkdir -p "$root/skills/alpha/references"
printf 'See [other](../SKILL.md) and ![img](../gone.png "title")\n' > "$root/skills/alpha/references/a.md"
expect_problem "dead image link with title" "skills/alpha/references/a.md:1: dead link '../gone.png'"

fixture several-links
printf '[a](https://example.com) and [b](gone.md) and [c](README.md)\n' > "$root/README.md"
expect_problem "several links per line" "README.md:1: dead link 'gone.md'"

fixture ignored-links
mkdir -p "$root/docs"
printf 'x\n' > "$root/docs/page.md"
{
  printf '```\n[x](nope.md)\n```\n'
  printf '~~~\n[x](nope.md)\n~~~\n'
  printf 'inline `[x](nope.md)` code\n'
  printf '[a](https://example.com/x) [b](#section) [c](mailto:a@b.c) [d](ftp://host/x)\n'
  printf '[e](docs/page.md#frag) [f](<docs/page.md> "title") [g](docs/page.md?x=1) [h](docs)\n'
} > "$root/README.md"
expect_ok "ignored and valid links" "validate-skills: OK, 0 skills, 2 Markdown files"

fixture excluded-dirs
mkdir -p "$root/.git" "$root/.cache" "$root/node_modules/p"
printf '[x](nope.md)\n' > "$root/.git/a.md"
printf '[x](nope.md)\n' > "$root/.cache/a.md"
printf '[x](nope.md)\n' > "$root/node_modules/p/a.md"
expect_ok "excluded directories" "validate-skills: OK, 0 skills, 0 Markdown files"

fixture several-problems
mkdir -p "$root/skills/alpha"
printf -- '---\nname: foo\n---\n[x](gone.md)\n' > "$root/skills/alpha/SKILL.md"
run
[ "$rc" -eq 1 ] || fail "several problems" "exit $rc, want 1"
grep -Fx "validate-skills: 3 problems" "$base/err" > /dev/null || fail "several problems" "want 3 problems, got: $(cat "$base/err")"

echo "validate-skills.test.sh: all cases passed"
