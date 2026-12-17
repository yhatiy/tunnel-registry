#!/usr/bin/env bash
# Harness for bin/tunnel. A stub ssh keeps the suite offline.
set -uo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TUNNEL="$ROOT/bin/tunnel"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

STUB="$WORK/bin"
mkdir -p "$STUB"
cat >"$STUB/ssh" <<'STUB_SSH'
#!/usr/bin/env bash
exec sleep 30
STUB_SSH
chmod +x "$STUB/ssh"

cat >"$WORK/registry.yml" <<'YAML'
tunnels:
  - name: db
    host: 10.0.0.31
    port: 5432
    local: 15432
    user: deploy
  - name: broken
    host: 10.0.0.31
    port: 5432
YAML

cat >"$WORK/dup.yml" <<'YAML'
tunnels:
  - name: db
    host: 10.0.0.31
    port: 5432
    local: 15432
  - name: db
    host: 10.0.0.32
    port: 5432
    local: 15433
YAML

export TUNNEL_REGISTRY="$WORK/registry.yml"
export TUNNEL_RUN_DIR="$WORK/run"
export TUNNEL_SSH="$STUB/ssh"
export PATH="$STUB:$PATH"

pass=0
fail=0

check() {
  local label=$1 expected=$2 actual=$3
  if [ "$expected" = "$actual" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s\n  expected: %s\n  actual:   %s\n' "$label" "$expected" "$actual"
  fi
}

check "list names" "db broken" "$("$TUNNEL" list | awk '{print $1}' | paste -sd' ' -)"
check "status stopped" "db stopped" "$("$TUNNEL" status db)"

"$TUNNEL" start db >/dev/null
check "start exit" "0" "$?"
check "status running" "db running" "$("$TUNNEL" status db | cut -d' ' -f1-2)"

"$TUNNEL" start db >/dev/null
check "second start" "db already running" "$("$TUNNEL" start db | cut -d' ' -f1-3)"

"$TUNNEL" stop db >/dev/null
check "stop exit" "0" "$?"
check "status after stop" "db stopped" "$("$TUNNEL" status db)"

"$TUNNEL" check >/dev/null 2>&1
check "check flags broken entry" "1" "$?"

TUNNEL_REGISTRY="$WORK/dup.yml" "$TUNNEL" check >/dev/null 2>&1
check "duplicate flagged" "1" "$?"

TUNNEL_REGISTRY="$WORK/dup.yml" "$TUNNEL" list >/dev/null 2>&1
check "list works with duplicates" "0" "$?"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
