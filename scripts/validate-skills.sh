#!/bin/sh
set -eu

if ! command -v node >/dev/null 2>&1; then
  echo "validate-skills: node is required" >&2
  exit 2
fi

root=${1:-$(cd "$(dirname "$0")/.." && pwd)}
root=${root%/}
tab=$(printf '\t')

mkdir -p "$root/.cache"
problems="$root/.cache/validate-skills.$$.problems"
list="$root/.cache/validate-skills.$$.list"
: > "$problems"
trap 'rm -f "$problems" "$list"' EXIT

report() {
  printf '%s: %s\n' "$1" "$2" >> "$problems"
}

value_of() {
  printf '%s\n' "$1" | sed -n "s/^$2:[[:space:]]*//p" | head -n 1 |
    sed -e 's/[[:space:]]*$//' -e 's/^"\(.*\)"$/\1/' -e "s/^'\\(.*\\)'\$/\\1/"
}

chars_of() {
  n=$(printf '%s' "$1" | wc -m)
  echo $((n + 0))
}

skills=0
if [ -d "$root/skills" ]; then
  for entry in "$root"/skills/*; do
    [ -e "$entry" ] || continue
    dir=$(basename "$entry")
    if [ ! -d "$entry" ]; then
      report "skills/$dir" "only skill directories belong in skills/"
      continue
    fi
    skills=$((skills + 1))
    file="$entry/SKILL.md"
    rel="skills/$dir/SKILL.md"
    if [ ! -f "$file" ]; then
      report "$rel" "missing SKILL.md"
      continue
    fi
    lines=$(awk 'END { print NR }' "$file")
    if [ "$lines" -ge 500 ]; then
      report "$rel" "SKILL.md has $lines lines, must be fewer than 500"
    fi
    first=$(sed -n 1p "$file")
    if [ "$first" != "---" ]; then
      report "$rel" "frontmatter must start on line 1 with ---"
      continue
    fi
    close=$(awk 'NR > 1 && $0 == "---" { print NR; exit }' "$file")
    if [ -z "$close" ]; then
      report "$rel" "frontmatter is not closed with ---"
      continue
    fi
    block=$(sed -n "2,$((close - 1))p" "$file")
    if printf '%s\n' "$block" | grep -q '^name:'; then
      name=$(value_of "$block" name)
      len=$(chars_of "$name")
      if ! printf '%s\n' "$name" | grep -Eq '^[a-z0-9]+(-[a-z0-9]+)*$' || [ "$len" -gt 64 ]; then
        report "$rel" "name '$name' must be 1 to 64 characters of a-z, 0-9 and single hyphens inside"
      fi
      if [ "$name" != "$dir" ]; then
        report "$rel" "name '$name' must equal the directory name '$dir'"
      fi
    else
      report "$rel" "name is missing"
    fi
    description=$(value_of "$block" description)
    if [ -z "$description" ]; then
      report "$rel" "description is missing"
    else
      dlen=$(chars_of "$description")
      if [ "$dlen" -gt 1024 ]; then
        report "$rel" "description has $dlen characters, at most 1024"
      fi
    fi
  done
fi

{
  if [ -d "$root/skills" ]; then
    find "$root/skills" -type f -name '*.json'
  fi
  if [ -f "$root/package.json" ]; then
    echo "$root/package.json"
  fi
} | sort > "$list"
while IFS= read -r f; do
  if ! msg=$(node -e 'try { JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")) } catch (e) { console.log(e.message); process.exit(1) }' "$f"); then
    report "${f#"$root"/}" "invalid JSON ($msg)"
  fi
done < "$list"

find "$root" \( -path "$root/.git" -o -path "$root/.cache" -o -path "$root/node_modules" \) -prune -o -type f -name '*.md' -print | sort > "$list"
markdown=$(wc -l < "$list")
markdown=$((markdown + 0))

extract='
/^ *(```|~~~)/ { fence = !fence; next }
fence { next }
{
  line = $0
  gsub(/`[^`]*`/, "", line)
  while (match(line, /\]\([^)]*\)/)) {
    print NR "\t" substr(line, RSTART + 2, RLENGTH - 3)
    line = substr(line, RSTART + RLENGTH)
  }
}
'

while IFS= read -r f; do
  rel=${f#"$root"/}
  fdir=$(dirname "$f")
  links="$root/.cache/validate-skills.$$.links"
  awk "$extract" "$f" > "$links"
  while IFS="$tab" read -r lineno target; do
    target=$(printf '%s' "$target" | sed -e 's/ "[^"]*"$//' -e 's/^<\(.*\)>$/\1/')
    case "$target" in
      http://* | https://* | mailto:* | '#'* | *://*) continue ;;
      /*)
        report "$rel:$lineno" "link '$target' must be relative"
        continue
        ;;
    esac
    path=${target%%#*}
    path=${path%%\?*}
    [ -n "$path" ] || continue
    if [ ! -e "$fdir/$path" ]; then
      report "$rel:$lineno" "dead link '$target'"
    fi
  done < "$links"
  rm -f "$links"
done < "$list"

count=$(wc -l < "$problems")
count=$((count + 0))
if [ "$count" -gt 0 ]; then
  cat "$problems" >&2
  echo "validate-skills: $count problems" >&2
  exit 1
fi
echo "validate-skills: OK, $skills skills, $markdown Markdown files"
