#!/bin/sh
set -eu

if ! command -v node >/dev/null 2>&1; then
  echo "reminders.sh: node is required" >&2
  exit 2
fi

usage_line='reminders.sh [--channel <name>] add <name> <schedule> <action> <prompt> | tick [--now <time>]'
NL='
'

usage() {
  printf 'reminders.sh: usage: %s\n' "$usage_line" >&2
  exit 2
}

channel=
if [ "${1:-}" = "--channel" ]; then
  [ $# -ge 2 ] || usage
  channel=$2
  shift 2
fi
[ $# -ge 1 ] || usage
sub=$1
shift
case $sub in
  add) want=4 ;;
  tick) want=0 ;;
  *) usage ;;
esac

n=0
have_now=0
nowarg=
p1=
p2=
p3=
p4=
while [ $# -gt 0 ]; do
  if [ "$1" = "--now" ]; then
    [ $# -eq 2 ] || usage
    have_now=1
    nowarg=$2
    break
  fi
  n=$((n + 1))
  [ "$n" -le "$want" ] || usage
  case $n in
    1) p1=$1 ;;
    2) p2=$1 ;;
    3) p3=$1 ;;
    4) p4=$1 ;;
  esac
  shift
done
[ "$n" -eq "$want" ] || usage

COMMON_JS='
const pad = (n, w = 2) => String(n).padStart(w, "0");
const fmt = (d) => `${pad(d.getFullYear(), 4)}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
const validDate = (y, m, d) => m >= 1 && m <= 12 && d >= 1 && d <= new Date(Date.UTC(y, m, 0)).getUTCDate();
const parseStamp = (s) => {
  const m = /^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d)$/.exec(s);
  if (!m) return null;
  const [y, mo, d, h, mi] = m.slice(1).map(Number);
  if (!validDate(y, mo, d) || h > 23 || mi > 59) return null;
  return new Date(y, mo - 1, d, h, mi).getTime();
};
const parseSchedule = (s) => {
  let m = /^daily (\d\d):(\d\d)$/.exec(s);
  if (m) {
    const h = Number(m[1]);
    const mi = Number(m[2]);
    return h <= 23 && mi <= 59 ? { kind: "daily", h, mi } : null;
  }
  m = /^once (.+)$/.exec(s);
  if (m) {
    const ms = parseStamp(m[1]);
    return ms === null ? null : { kind: "once", stamp: m[1], ms };
  }
  return null;
};
const nextDaily = (h, mi, now) => {
  const n = new Date(now);
  let y = n.getFullYear();
  let mo = n.getMonth();
  let d = n.getDate();
  if (new Date(y, mo, d, h, mi).getTime() <= now) {
    const t = new Date(Date.UTC(y, mo, d + 1));
    y = t.getUTCFullYear();
    mo = t.getUTCMonth();
    d = t.getUTCDate();
  }
  return { stamp: `${pad(y, 4)}-${pad(mo + 1)}-${pad(d)}T${pad(h)}:${pad(mi)}`, ms: new Date(y, mo, d, h, mi).getTime() };
};
'

NOW_JS='
const [flag, v] = process.argv.slice(1);
const ms = flag === "1" ? Date.parse(v) : Date.now();
if (Number.isNaN(ms)) {
  process.stderr.write(`reminders.sh: --now must be an ISO 8601 time, got \x27${v}\x27\n`);
  process.exit(2);
}
process.stdout.write(String(Math.floor(ms / 1000) * 1000));
'

PLAN_JS='
const [nowS, name, schedule, action, prompt] = process.argv.slice(1);
const now = Number(nowS);
const fail = (m) => {
  process.stderr.write(`reminders.sh: ${m}\n`);
  process.exit(2);
};
const oneLine = (s, max) => {
  const n = [...s].length;
  return n >= 1 && n <= max && !/[\r\n]/.test(s);
};
const esc = (s) => s.replace(/[\\"]/g, (c) => `\\${c}`);
if (!oneLine(name, 60)) fail("name must be 1 to 60 characters on one line");
const sch = parseSchedule(schedule);
if (!sch) fail(`schedule must be daily HH:MM or once YYYY-MM-DDTHH:MM, got \x27${schedule}\x27`);
if (action !== "questionnaire" && action !== "notify") fail(`action must be questionnaire or notify, got \x27${action}\x27`);
if (!oneLine(prompt, 200)) fail("prompt must be 1 to 200 characters on one line");
if (sch.kind === "once" && sch.ms <= now) fail(`once time ${sch.stamp} is not in the future`);
const next = sch.kind === "daily" ? nextDaily(sch.h, sch.mi, now).stamp : sch.stamp;
const body = [
  "---",
  `schedule: "${esc(schedule)}"`,
  "enabled: true",
  `next: "${esc(next)}"`,
  `action: ${action}`,
  `prompt: "${esc(prompt)}"`,
  "---",
  "",
  "A kitchen reminder. Edit `enabled`, `schedule` or `next` above to pause or move it, and delete this canvas to delete it. `schedule` is `daily HH:MM` or `once YYYY-MM-DDTHH:MM`, times are local to the machine the agent runs on. When you change `schedule`, also set `next` to the next time it should fire. Nothing fires while no agent session runs.",
  ""
].join("\n");
process.stdout.write(JSON.stringify({ name, schedule, action, prompt, next, body }));
'

PLAN_OUT_JS='
const plan = JSON.parse(process.argv[1]);
const created = JSON.parse(require("fs").readFileSync(0, "utf8"));
process.stdout.write(JSON.stringify({
  id: created.id,
  number: created.number,
  title: `Reminder: ${plan.name}`,
  schedule: plan.schedule,
  enabled: true,
  next: plan.next,
  action: plan.action,
  prompt: plan.prompt
}) + "\n");
'

LIST_JS='
const list = JSON.parse(require("fs").readFileSync(0, "utf8"));
for (const c of list.canvases || []) {
  if (typeof c.title === "string" && c.title.startsWith("Reminder: ")) {
    process.stdout.write(JSON.stringify({ id: c.id, number: c.number, title: c.title }) + "\n");
  }
}
'

EVAL_JS='
const now = Number(process.argv[1]);
const input = JSON.parse(require("fs").readFileSync(0, "utf8"));
const out = (o) => process.stdout.write(JSON.stringify(o) + "\n");
const unquote = (raw) => {
  const v = raw.trim();
  if (v.length >= 2 && v[0] === "\"" && v[v.length - 1] === "\"") return v.slice(1, -1).replace(/\\(["\\])/g, "$1");
  if (v.length >= 2 && v[0] === "\x27" && v[v.length - 1] === "\x27") return v.slice(1, -1).replace(/\x27\x27/g, "\x27");
  return v;
};
const main = () => {
  const problem = (p) => out({ kind: "error", problem: p });
  const body = typeof input.body === "string" ? input.body : "";
  const lines = body.split("\n");
  const bare = (l) => l.replace(/\r$/, "");
  let close = -1;
  if (bare(lines[0]) === "---") {
    for (let i = 1; i < lines.length; i++) {
      const l = bare(lines[i]);
      if (l === "---" || l === "...") {
        close = i;
        break;
      }
    }
  }
  if (close < 0) return problem("no frontmatter");
  const f = {};
  for (let i = 1; i < close; i++) {
    const m = /^([A-Za-z][A-Za-z0-9_-]*):(?:[ \t]+(.*))?$/.exec(bare(lines[i]));
    if (m) f[m[1]] = { index: i, value: unquote(m[2] === undefined ? "" : m[2]) };
  }
  const sch = f.schedule ? parseSchedule(f.schedule.value) : null;
  if (!sch) return problem("schedule must be daily HH:MM or once YYYY-MM-DDTHH:MM");
  const nextMs = f.next ? parseStamp(f.next.value) : null;
  if (nextMs === null) return problem("next must be YYYY-MM-DDTHH:MM");
  const action = f.action ? f.action.value : "";
  if (action !== "questionnaire" && action !== "notify") return problem("action must be questionnaire or notify");
  const prompt = f.prompt ? f.prompt.value : "";
  if (prompt === "") return problem("prompt is missing");
  let enabled = true;
  if (f.enabled) {
    if (f.enabled.value !== "true" && f.enabled.value !== "false") return problem("enabled must be true or false");
    enabled = f.enabled.value === "true";
  }
  if (!enabled) return out({ kind: "disabled" });
  if (nextMs > now) return out({ kind: "future", nextMs });
  const kind = now - nextMs <= 3600000 ? "due" : "skipped";
  const result = lines.slice();
  let newNext = null;
  let newMs = null;
  if (sch.kind === "daily") {
    const nx = nextDaily(sch.h, sch.mi, now);
    result[f.next.index] = `next: "${nx.stamp}"`;
    newNext = nx.stamp;
    newMs = nx.ms;
  } else if (f.enabled) {
    result[f.enabled.index] = "enabled: false";
  } else {
    result.splice(close, 0, "enabled: false");
  }
  return out({
    kind,
    version: input.version,
    action,
    prompt,
    scheduled: f.next.value,
    next: newNext,
    nextMs: newMs,
    body: result.join("\n")
  });
};
main();
'

FINAL_JS='
const now = Number(process.argv[1]);
const text = require("fs").readFileSync(0, "utf8");
const due = [];
const skipped = [];
const errors = [];
let earliest = null;
for (const line of text.split("\n")) {
  if (line === "") continue;
  const { meta, res } = JSON.parse(line);
  if (res.kind === "error") {
    errors.push({ id: meta.id, number: meta.number, title: meta.title, problem: res.problem });
    continue;
  }
  if (typeof res.nextMs === "number" && (earliest === null || res.nextMs < earliest)) earliest = res.nextMs;
  if (res.kind === "due" || res.kind === "skipped") {
    const entry = {
      id: meta.id,
      number: meta.number,
      title: meta.title,
      action: res.action,
      prompt: res.prompt,
      scheduled: res.scheduled,
      next: res.next
    };
    (res.kind === "due" ? due : skipped).push(entry);
  }
}
const nextInSeconds = earliest === null ? null : Math.max(0, Math.ceil((earliest - now) / 1000));
const fmt2 = (d) => {
  const p = (n) => String(n).padStart(2, "0");
  return `${String(d.getFullYear()).padStart(4, "0")}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}`;
};
process.stdout.write(JSON.stringify({ now: fmt2(new Date(now)), due, skipped, errors, nextInSeconds }) + "\n");
'

JGET_JS='
const o = JSON.parse(require("fs").readFileSync(0, "utf8"));
const v = o[process.argv[1]];
process.stdout.write(v === undefined || v === null ? "" : String(v));
'

now=$(node -e "$NOW_JS" "$have_now" "$nowarg") || exit 2

jget() {
  node -e "$JGET_JS" "$1"
}

av_chan() {
  if [ -n "$channel" ]; then
    agent-view --channel "$channel" "$@"
  else
    agent-view "$@"
  fi
}

case $sub in
  add)
    plan=$(node -e "$COMMON_JS$PLAN_JS" "$now" "$p1" "$p2" "$p3" "$p4") || exit 2
    if out=$(printf '%s' "$plan" | jget body | av_chan canvas create --title "Reminder: $p1" --body -); then
      :
    else
      rc=$?
      echo "reminders.sh: agent-view canvas create failed with exit $rc" >&2
      exit 1
    fi
    printf '%s' "$out" | node -e "$PLAN_OUT_JS" "$plan"
    ;;
  tick)
    if list=$(av_chan canvas list); then
      :
    else
      rc=$?
      echo "reminders.sh: agent-view canvas list failed with exit $rc" >&2
      exit 1
    fi
    metas=$(printf '%s' "$list" | node -e "$LIST_JS")
    results=$(printf '%s\n' "$metas" | while IFS= read -r meta; do
      [ -n "$meta" ] || continue
      id=$(printf '%s' "$meta" | jget id)
      tries=0
      while :; do
        if get=$(agent-view canvas get "$id" </dev/null); then
          :
        else
          rc=$?
          res="{\"kind\":\"error\",\"problem\":\"agent-view canvas get failed with exit $rc\"}"
          break
        fi
        res=$(printf '%s' "$get" | node -e "$COMMON_JS$EVAL_JS" "$now")
        kind=$(printf '%s' "$res" | jget kind)
        case $kind in
          due | skipped) ;;
          *) break ;;
        esac
        version=$(printf '%s' "$res" | jget version)
        if printf '%s' "$res" | jget body | agent-view canvas update "$id" --body - --base-version "$version" >/dev/null; then
          break
        else
          rc=$?
        fi
        if [ "$rc" -ne 6 ]; then
          res="{\"kind\":\"error\",\"problem\":\"agent-view canvas update failed with exit $rc\"}"
          break
        fi
        tries=$((tries + 1))
        if [ "$tries" -ge 3 ]; then
          res='{"kind":"error","problem":"conflict after 3 attempts"}'
          break
        fi
      done
      printf '{"meta":%s,"res":%s}\n' "$meta" "$res"
    done)
    printf '%s\n' "$results" | node -e "$COMMON_JS$FINAL_JS" "$now"
    ;;
esac
