#!/bin/bash
# usage: run.sh <variant> <reps> <scenario>...
E=$(cd "$(dirname "$0")" && pwd)
one() {
  v=$1 s=$2 r=$3
  out=$E/runs/$v-$s-$r.txt
  [ -s "$out" ] && return
  p=$(mktemp)
  python3 - "$E" "$v" "$s" > "$p" << 'PY'
import sys
E,v,s=sys.argv[1:4]
print(open(f"{E}/frame.md").read().replace("{{SKILL}}",open(f"{E}/skills/{v}/SKILL.md").read().strip())+open(f"{E}/scenarios/{s}.md").read())
PY
  d=$(mktemp -d)
  (cd "$d" && timeout 120 claude -p --setting-sources "" --disable-slash-commands --strict-mcp-config \
    --tools "" --model "${MODEL:-claude-opus-5-5}" --no-session-persistence --output-format text < "$p" > "$out.tmp" 2> "$d/err.txt") \
    && mv "$out.tmp" "$out" || echo "FAILED $v $s $r: $(tail -2 "$d/err.txt")" >&2
  rm -rf "$d" "$p"
}
export -f one
export E
v=$1 reps=$2
shift 2
for s in "$@"; do for r in $(seq 1 "$reps"); do echo "$v $s $r"; done; done | xargs -P 8 -L 1 bash -c 'one $0 $1 $2'
