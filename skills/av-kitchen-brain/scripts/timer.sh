#!/bin/sh
set -eu

if ! command -v node > /dev/null 2>&1; then
  echo "timer.sh: node is required" >&2
  exit 2
fi

usage_line='timer.sh start <messageId> <label> <duration> | tick <messageId> | cancel <messageId> [--now <time>]'

usage() {
  echo "timer.sh: usage: $usage_line" >&2
  exit 2
}

LIB='
const [cmd, ...a] = process.argv.slice(1);
const pad = (n) => String(n).padStart(2, "0");
const iso = (s) => new Date(s * 1000).toISOString().replace(/\.\d+Z$/, "Z");
const local = (s) => {
  const d = new Date(s * 1000);
  return pad(d.getHours()) + ":" + pad(d.getMinutes());
};
const secs = (t) => Math.floor(Date.parse(t) / 1000);
const remaining = (s) => {
  const r = Math.max(0, s);
  const h = Math.floor(r / 3600);
  const m = Math.floor((r % 3600) / 60);
  const ss = r % 60;
  return h > 0 ? h + ":" + pad(m) + ":" + pad(ss) : m + ":" + pad(ss);
};
const readStdin = () => require("fs").readFileSync(0, "utf8");
const progressOf = (start, end, now) =>
  Math.min(100, Math.max(0, Math.floor((100 * (now - start)) / (end - start))));
if (cmd === "now") {
  const ms = a[0] === "" ? Date.now() : Date.parse(a[0]);
  if (Number.isNaN(ms)) process.exit(1);
  console.log(Math.floor(ms / 1000));
} else if (cmd === "label") {
  const n = [...a[0]].length;
  process.exit(n >= 1 && n <= 40 && !/[\r\n]/.test(a[0]) ? 0 : 1);
} else if (cmd === "duration") {
  const m = /^(?:(\d+)|(\d+)m|(\d+)s|(\d+)m(\d+)s)$/.exec(a[0]);
  if (!m) process.exit(1);
  const total = m[1] !== undefined ? m[1] * 60
    : m[2] !== undefined ? m[2] * 60
    : m[3] !== undefined ? Number(m[3])
    : m[4] * 60 + Number(m[5]);
  if (!(total >= 1 && total <= 86400)) process.exit(1);
  console.log(total);
} else if (cmd === "iso") {
  console.log(iso(Number(a[0])));
} else if (cmd === "render") {
  const [state, label, startT, endT, nowS] = a;
  const start = secs(startT);
  const end = secs(endT);
  const now = Number(nowS);
  const badge = { running: ["Running", "warning"], done: ["Done", "success"], cancelled: ["Cancelled", "neutral"] }[state];
  const value = state === "done" ? 100 : progressOf(start, end, now);
  const rem = state === "running" ? remaining(end - now) : state === "done" ? "0:00" : "-";
  const blocks = [
    { type: "badge", id: "state", label: badge[0], tone: badge[1] },
    { type: "progress", id: "elapsed", label: "Elapsed", value },
    { type: "fields", id: "times", items: [
      { label: "Started", value: local(start) },
      { label: "Ends at", value: local(end) },
      { label: "Remaining", value: rem },
    ] },
  ];
  if (state === "running") {
    blocks.push({ type: "button", id: "cancel", label: "Cancel", value: startT + "/" + endT, tone: "danger" });
  }
  console.log(JSON.stringify({ title: "Timer: " + label, blocks }));
} else if (cmd === "probe") {
  let d;
  try {
    d = JSON.parse(readStdin()).definition;
  } catch (e) {
    process.exit(3);
  }
  const blocks = d && Array.isArray(d.blocks) ? d.blocks : [];
  const kind = (b) => String(b && b.type).toLowerCase();
  const title = d && typeof d.title === "string" ? d.title : "";
  const badge = blocks.find((b) => kind(b) === "badge" && b.id === "state");
  if (!title.startsWith("Timer: ") || !badge) process.exit(3);
  let state = null;
  let start = "-";
  let end = "-";
  if (badge.label === "Done") state = "done";
  else if (badge.label === "Cancelled") state = "cancelled";
  else {
    const btn = blocks.find((b) => kind(b) === "button" && b.id === "cancel");
    const m = btn && typeof btn.value === "string" ? /^([^/]+)\/([^/]+)$/.exec(btn.value) : null;
    if (m && !Number.isNaN(Date.parse(m[1])) && !Number.isNaN(Date.parse(m[2]))) {
      state = "running";
      start = m[1];
      end = m[2];
    }
  }
  if (!state) process.exit(3);
  const fields = { state, label: title.slice(7), start, end };
  console.log(fields[a[0]]);
} else if (cmd === "out") {
  const [id, label, state, start, end, nowS] = a;
  const known = start !== "-";
  console.log(JSON.stringify({
    messageId: id,
    label,
    state,
    start: known ? start : null,
    end: known ? end : null,
    remainingSeconds: known ? Math.max(0, secs(end) - Number(nowS)) : null,
  }));
} else if (cmd === "posted") {
  let id;
  try {
    id = JSON.parse(readStdin()).messageId;
  } catch (e) {
    process.exit(1);
  }
  if (typeof id !== "string" || id === "") process.exit(1);
  console.log(id);
}
'

lib() {
  node -e "$LIB" -- "$@"
}

av() {
  av_sub=$1
  shift
  av_rc=0
  av_out=$(agent-view "$@" < /dev/null) || av_rc=$?
  if [ "$av_rc" -ne 0 ]; then
    echo "timer.sh: agent-view $av_sub failed with exit $av_rc" >&2
    exit 1
  fi
}

av_stdin() {
  av_sub=$1
  av_in=$2
  shift 2
  av_rc=0
  av_out=$(printf '%s\n' "$av_in" | agent-view "$@") || av_rc=$?
  if [ "$av_rc" -ne 0 ]; then
    echo "timer.sh: agent-view $av_sub failed with exit $av_rc" >&2
    exit 1
  fi
}

now_arg=""
n=0
p1=""
p2=""
p3=""
p4=""
while [ $# -gt 0 ]; do
  if [ "$1" = "--now" ]; then
    [ $# -ge 2 ] || usage
    now_arg=$2
    shift 2
    continue
  fi
  n=$((n + 1))
  case $n in
    1) p1=$1 ;;
    2) p2=$1 ;;
    3) p3=$1 ;;
    4) p4=$1 ;;
    *) usage ;;
  esac
  shift
done

case "$p1:$n" in
  start:4 | tick:2 | cancel:2) ;;
  *) usage ;;
esac

if [ "$p1" = "start" ]; then
  if ! lib label "$p3"; then
    echo "timer.sh: label must be 1 to 40 characters on one line" >&2
    exit 2
  fi
  if ! duration=$(lib duration "$p4"); then
    echo "timer.sh: duration must be like 9, 9m, 90s or 1m30s, got '$p4'" >&2
    exit 2
  fi
fi

if ! now=$(lib now "$now_arg"); then
  echo "timer.sh: --now must be an ISO 8601 time, got '$now_arg'" >&2
  exit 2
fi

case "$p1" in
  start)
    start=$(lib iso "$now")
    end=$(lib iso $((now + duration)))
    widget=$(lib render "running" "$p3" "$start" "$end" "$now")
    av_stdin "widget post" "$widget" widget post - --reply "$p2" --body "Timer: $p3"
    timer_id=$(printf '%s' "$av_out" | lib posted) || {
      echo "timer.sh: agent-view widget post failed with exit 0" >&2
      exit 1
    }
    av pin pin "$timer_id"
    lib out "$timer_id" "$p3" running "$start" "$end" "$now"
    ;;
  tick | cancel)
    av "widget get" widget get "$p2"
    got=$av_out
    field() {
      printf '%s' "$got" | lib probe "$1"
    }
    state=$(field state) || {
      echo "timer.sh: message $p2 has no timer widget" >&2
      exit 1
    }
    label=$(field label)
    start=$(field start)
    end=$(field end)
    result=$state
    if [ "$state" = "running" ]; then
      if [ "$p1" = "tick" ] && [ "$(lib now "$end")" -gt "$now" ]; then
        widget=$(lib render "running" "$label" "$start" "$end" "$now")
        av_stdin "widget set" "$widget" widget set "$p2" -
      else
        if [ "$p1" = "tick" ]; then
          result=finished
          widget=$(lib render "done" "$label" "$start" "$end" "$now")
        else
          result=cancelled
          widget=$(lib render "cancelled" "$label" "$start" "$end" "$now")
        fi
        av_stdin "widget set" "$widget" widget set "$p2" -
        av pin pin "$p2" --remove
      fi
    fi
    lib out "$p2" "$label" "$result" "$start" "$end" "$now"
    ;;
esac
