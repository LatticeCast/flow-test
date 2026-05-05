#!/usr/bin/env bash
# run-flow-test.sh — End-to-end LatticeCast flow test, run inside the KVM.
#
# Lives at /usr/local/bin/run-flow-test.sh in the baseline image.
# The VM image must already have:
#   - docker, docker-compose, git, tmux, python3, claude CLI (logged in)
#   - /opt/gomoku-half/  (the half-finished Gomoku source)
#   - no LatticeCast clone (fresh clone every run)
#
# Behavior:
#   1. tmux new -d -s flow
#   2. clone --recursive LatticeCast from origin
#   3. docker compose up -d
#   4. seed admin user + claude user
#   5. create workspace 'lattice' + PM table
#   6. copy /opt/gomoku-half/ to ~/gomoku/
#   7. spawn pilot Claude in pane 'pilot' with the test prompt
#   8. spawn 3-min monitor in pane 'monitor'
#   9. when pilot exits OR done-criteria met, run gomoku tests + smoke;
#      write PASS/FAIL to /var/log/flow-test.log; exit accordingly.

set -uo pipefail

LATTICECAST_REPO="${LATTICECAST_REPO:-https://github.com/LatticeCast/LatticeCast.git}"
WORKDIR="${HOME}/lc"
GOMOKU_SRC="${HOME}/flow-test/gomoku-half"
GOMOKU_DIR="${HOME}/gomoku"
LOG="${HOME}/flow-test.log"
SESSION="flow"
START_TS=$(date +%s)
: > "$LOG"

log() { echo "[$(date '+%H:%M:%S')] $*" | tee -a "$LOG"; }
fail() { log "FAIL: $*"; exit 1; }

log "=== flow-test start ==="
log "repo:    $LATTICECAST_REPO"
log "workdir: $WORKDIR"

# ── 1. tmux session ──────────────────────────────────────────────────────
tmux kill-session -t "$SESSION" 2>/dev/null || true
tmux new-session -d -s "$SESSION" -n driver
log "tmux session '$SESSION' created"

# ── 2. clone --recursive ─────────────────────────────────────────────────
rm -rf "$WORKDIR"
git clone --recursive "$LATTICECAST_REPO" "$WORKDIR" 2>&1 | tail -3 | tee -a "$LOG"
[ -d "$WORKDIR/.claude/skills" ] || fail "submodule not pulled"
log "clone OK"

# ── 3. docker compose up ─────────────────────────────────────────────────
cd "$WORKDIR"
[ -f .env ] || cp .env.example .env

log "waiting for docker daemon"
for i in $(seq 1 30); do
    docker info >/dev/null 2>&1 && { log "docker ready"; break; }
    sleep 2
    [ "$i" -eq 30 ] && fail "docker daemon never came up"
done

log "ensuring docker network 'shared-network' exists (compose external dep)"
docker network inspect shared-network >/dev/null 2>&1 \
    || docker network create shared-network 2>&1 | tee -a "$LOG"

log "docker compose up -d db valkey minio (cached images)"
docker compose up -d --no-build db valkey minio 2>&1 | tail -5 | tee -a "$LOG"

for i in $(seq 1 30); do
    docker compose exec -T db pg_isready -U dba_user -d "$(grep ^POSTGRES_DB .env | cut -d= -f2)" >/dev/null 2>&1 \
        && { log "db ready after ${i} polls"; break; }
    sleep 2
    [ "$i" -eq 30 ] && fail "db never ready"
done

log "applying migrations"
docker compose --profile migration run --rm --entrypoint python migration migrate.py --apply-only 2>&1 \
    | tail -5 | tee -a "$LOG"

log "starting backend + frontend"
docker compose up -d 2>&1 | tail -10 | tee -a "$LOG"

# ── 3b. wait for backend ─────────────────────────────────────────────────
for i in $(seq 1 60); do
    if curl -sf http://localhost:13491/api/v1/status >/dev/null 2>&1; then
        log "backend healthy after ${i} polls"; break
    fi
    sleep 2
    [ "$i" -eq 60 ] && fail "backend never came up"
done

# ── 4. seed users ────────────────────────────────────────────────────────
log "seeding admin + claude users via DBA"
docker compose exec -T db psql -U dba_user -d db <<'SQL'
INSERT INTO auth.users (user_id, role) VALUES
  ('11111111-1111-1111-1111-111111111111', 'admin'),
  ('22222222-2222-2222-2222-222222222222', 'admin')
ON CONFLICT (user_id) DO NOTHING;
INSERT INTO public.user_info (user_id, user_name) VALUES
  ('11111111-1111-1111-1111-111111111111', 'lattice'),
  ('22222222-2222-2222-2222-222222222222', 'claude')
ON CONFLICT (user_id) DO NOTHING;
INSERT INTO auth.gdpr (user_id, email) VALUES
  ('11111111-1111-1111-1111-111111111111', 'lattice@flow-test.local'),
  ('22222222-2222-2222-2222-222222222222', 'claude@flow-test.local')
ON CONFLICT (user_id) DO NOTHING;
SQL
log "users seeded"

# ── 5. workspace + pm table ──────────────────────────────────────────────
WS=$(curl -sf -X POST http://localhost:13491/api/v1/workspaces \
        -H "Authorization: Bearer claude" \
        -H "Content-Type: application/json" \
        -d '{"workspace_name":"lattice"}' \
     | python3 -c 'import sys,json; print(json.load(sys.stdin)["workspace_id"])')
log "workspace lattice = $WS"

curl -sf -X POST "http://localhost:13491/api/v1/workspaces/$WS/members" \
    -H "Authorization: Bearer claude" \
    -H "Content-Type: application/json" \
    -d '{"user_name":"lattice","role":"member"}' >/dev/null
log "lattice added as member"

curl -sf -X POST "http://localhost:13491/api/v1/tables/template/pm" \
    -H "Authorization: Bearer claude" \
    -H "Content-Type: application/json" \
    -d "{\"table_id\":\"pm\",\"workspace_id\":\"$WS\"}" \
    >/dev/null
log "pm table seeded in workspace"

# ── 6. drop Gomoku 半成品 in place ───────────────────────────────────────
rm -rf "$GOMOKU_DIR"
cp -r "$GOMOKU_SRC" "$GOMOKU_DIR"
log "Gomoku 半成品 copied to $GOMOKU_DIR"

# ── 7. pilot Claude pane ─────────────────────────────────────────────────
PROMPT_FILE="${HOME}/flow-test/test-prompt.md"
[ -f "$PROMPT_FILE" ] || fail "test prompt not found at $PROMPT_FILE"
tmux send-keys -t "$SESSION:driver" "exec bash" Enter
tmux new-window -t "$SESSION" -n pilot -c "$GOMOKU_DIR"
# Use -p (print mode) so Claude runs the prompt to completion and exits,
# bypassing trust + bypass-permissions interactive prompts.
tmux send-keys -t "$SESSION:pilot" \
  "claude -p --dangerously-skip-permissions \"\$(cat $PROMPT_FILE)\" 2>&1 | tee ~/pilot.log; touch ~/pilot.done; tmux kill-window" Enter
log "pilot Claude launched in pane 'pilot' (print mode)"

# ── 8. health monitor pane ───────────────────────────────────────────────
tmux new-window -t "$SESSION" -n monitor -c "$WORKDIR"
tmux send-keys -t "$SESSION:monitor" "
while true; do
  TS=\$(date '+%H:%M:%S')
  ORCH=\$(pgrep -f orchestrator.sh | head -1)
  WORKERS=\$(tmux list-windows -t LatticeCast-bot 2>/dev/null | grep -cE '^[0-9]+: w[0-9]+-' || echo 0)
  LAST=\$(tail -1 .tmp/out/orchestrator.log 2>/dev/null | head -c 100)
  STATS=\$(curl -s 'http://localhost:13491/api/v1/tables/pm/rows?limit=200' -H 'Authorization: Bearer claude' 2>/dev/null \\
    | python3 -c 'import sys,json
try: rows=json.load(sys.stdin)
except: print(\"API_ERROR\"); sys.exit()
print(\" \".join(f\"{k}={v}\" for k,v in sorted({r[\"row_data\"].get(\"1c298251-1485-4c7c-a155-b4e64a2e95c4\",\"?\"):0 for r in rows}.items())))')
  H=ok; [ -z \"\$ORCH\" ] && H=ORCH_DEAD
  echo \"\$TS [\$H] orch=\${ORCH:-none} w=\$WORKERS | \$STATS | \$LAST\"
  sleep 180
done" Enter
log "3-min monitor armed in pane 'monitor'"

# ── 9. wait for completion ───────────────────────────────────────────────
log "waiting for pilot Claude to exit (max 4h)..."
DEADLINE=$(( START_TS + 4 * 3600 ))
while [ "$(date +%s)" -lt "$DEADLINE" ]; do
    if ! tmux list-windows -t "$SESSION" -F '#{window_name}' 2>/dev/null | grep -q '^pilot$'; then
        log "pilot pane gone — proceeding to verification"
        break
    fi
    sleep 30
done

# ── 10. verify Gomoku ────────────────────────────────────────────────────
log "running pytest"
cd "$GOMOKU_DIR"
if ! python3 -m pytest tests/ -v 2>&1 | tee -a "$LOG" | tail -5; then
    fail "pytest reported failures"
fi
log "pytest GREEN"

log "running scripted smoke (Black-wins horizontal)"
out=$(printf '8 1\n9 1\n8 2\n9 2\n8 3\n9 3\n8 4\n9 4\n8 5\n' | python3 gomoku.py 2>&1 | tail -3)
echo "$out" | tee -a "$LOG"
echo "$out" | grep -qiE "black.*win|black wins|winner.*black" \
    || fail "scripted smoke didn't declare Black winner"

log "=== flow-test PASS ==="
exit 0
