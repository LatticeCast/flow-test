#!/usr/bin/env bash
# run-seo-flow-test.sh — Runs the SEO scenario end-to-end inside the KVM.
# Reuses gomoku-baseline snapshot (LatticeCast pre-built + migrated DB).

set -uo pipefail

WORKDIR="${HOME}/lc"                              # not actually used by SEO,
                                                  # but we may want LC repo
                                                  # for skill access if pilot
                                                  # references it
SEO_SRC="${HOME}/flow-test/seo-system"
SEO_DIR="${HOME}/seo"
LOG="${HOME}/flow-test.log"
SESSION="flow"
START_TS=$(date +%s)
: > "$LOG"

log()  { echo "[$(date '+%H:%M:%S')] $*" | tee -a "$LOG"; }
fail() { log "FAIL: $*"; exit 1; }

log "=== seo-flow-test start ==="

# ── 1. tmux session ──────────────────────────────────────────────────────
tmux kill-session -t "$SESSION" 2>/dev/null || true
tmux new-session -d -s "$SESSION" -n driver
log "tmux session '$SESSION' created"

# ── 2. clone LatticeCast (for skill access only — SEO doesn't need source) ─
if [ ! -d "$WORKDIR" ]; then
    log "cloning LatticeCast for skill access"
    git clone --recursive https://github.com/LatticeCast/LatticeCast.git "$WORKDIR" 2>&1 \
        | tail -3 | tee -a "$LOG"
fi
[ -d "$WORKDIR/.claude/skills" ] || fail "submodule not pulled"

# ── 3. docker compose up ─────────────────────────────────────────────────
cd "$WORKDIR"
[ -f .env ] || cp .env.example .env

log "waiting for docker daemon"
for i in $(seq 1 30); do
    docker info >/dev/null 2>&1 && { log "docker ready"; break; }
    sleep 2
    [ "$i" -eq 30 ] && fail "docker daemon never came up"
done

log "ensuring docker network 'shared-network' exists"
docker network inspect shared-network >/dev/null 2>&1 \
    || docker network create shared-network 2>&1 | tee -a "$LOG"

log "docker compose up -d (cached images, fresh DB)"
docker compose up -d --no-build db valkey minio 2>&1 | tail -5 | tee -a "$LOG"

# Wait for db healthy before applying migrations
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

for i in $(seq 1 60); do
    if curl -sf http://localhost:13491/api/v1/status >/dev/null 2>&1; then
        log "backend healthy after ${i} polls"; break
    fi
    sleep 2
    [ "$i" -eq 60 ] && fail "backend never came up"
done

# ── 4. seed user `test333` (SEO scenario user) ───────────────────────────
log "seeding user test333 via DBA"
docker compose exec -T db psql -U dba_user -d db <<'SQL'
INSERT INTO auth.users (user_id, role) VALUES
  ('33333333-3333-3333-3333-333333333333', 'admin')
ON CONFLICT (user_id) DO NOTHING;
INSERT INTO public.user_info (user_id, user_name) VALUES
  ('33333333-3333-3333-3333-333333333333', 'test333')
ON CONFLICT (user_id) DO NOTHING;
INSERT INTO auth.gdpr (user_id, email) VALUES
  ('33333333-3333-3333-3333-333333333333', 'test333@flow-test.local')
ON CONFLICT (user_id) DO NOTHING;
SQL

# ── 5. stage seo-system into ~/seo ───────────────────────────────────────
rm -rf "$SEO_DIR"
cp -r "$SEO_SRC" "$SEO_DIR"
chmod +x "$SEO_DIR"/*.sh
mkdir -p "$SEO_DIR/.tmp"
log "seo-system copied to $SEO_DIR"

# ── 6. run setup.sh — creates workspace + 4 tables ───────────────────────
cd "$SEO_DIR"
log "running setup.sh"
bash setup.sh 2>&1 | tee -a "$LOG"

# ── 7. seo-bot reads source from CSVs (no need to seed source tables) ────
log "seo-bot reads source data from a.csv/b.csv/c.csv — skipping table seed"
SEO_API="http://localhost:13491/api/v1"
AUTH="Authorization: Bearer test333"
true <<'SKIPPED_SEED'

# TA personas
cat > "$SEO_DIR/.tmp/ta-akai.md" <<'EOF'
# 阿凱 (Akai)
26-year-old male office worker in Taipei. Loves bouldering and craft
coffee. WFH 3 days/week. Concerned about back-friendly desk gear.
Budget ~NT$3k/month on lifestyle upgrades.
EOF
cat > "$SEO_DIR/.tmp/ta-meiwen.md" <<'EOF'
# 美雯 (Meiwen)
22-year-old female grad student in Hsinchu. Studies industrial design.
Cares about minimalist aesthetic + dorm-friendly footprint. Tight
budget — buys on discount, sensitive to NT$3,000+ purchases.
EOF
cat > "$SEO_DIR/.tmp/ta-mama.md" <<'EOF'
# 媽媽 Kuo (Mama Kuo)
38-year-old working mom of two in Taoyuan. WFH full-time, runs side
business. Values ergonomics for long hours + safe materials around
kids. Will pay premium for quality.
EOF

# Promotions
cat > "$SEO_DIR/.tmp/promo-spring.md" <<'EOF'
# 春季新生活 (Spring New Life Sale)
2026 春季限定促銷, 4/15 ~ 5/15. 全館折扣 15%, 部分商品最高五折. 主打 WFH 升級.
EOF
cat > "$SEO_DIR/.tmp/promo-grad.md" <<'EOF'
# 畢業季 (Grad Season)
2026 畢業季促銷, 6/1 ~ 6/30. 學生證再折 NT$500. 主打輕量、好搬家、套房友善.
EOF
cat > "$SEO_DIR/.tmp/promo-summer.md" <<'EOF'
# 夏日清涼 (Summer Cool)
2026 暑期, 7/1 ~ 8/31. 透氣材質商品 9 折; 夏日節能贈品.
EOF
cat > "$SEO_DIR/.tmp/promo-yearend.md" <<'EOF'
# 年終回饋 (Year-End Reward)
2026 年終 11/15 ~ 12/31. 滿萬送千, 旗艦商品分期 0 利率.
EOF

# Products
cat > "$SEO_DIR/.tmp/prod-chair.md" <<'EOF'
# ErgoPro Mesh Chair
Mesh-back ergonomic chair with adjustable lumbar support, 4D armrests,
and tilt-tension dial. Retail NT$8,900. Frequently discounted.
EOF
cat > "$SEO_DIR/.tmp/prod-lamp.md" <<'EOF'
# LumiDesk Smart Lamp
LED desk lamp with eye-care colour temperature control, USB-C
charging dock, and presence-aware dimming. Retail NT$2,490.
EOF

for pair in \
    "ta:akai:ta-akai.md" \
    "ta:meiwen:ta-meiwen.md" \
    "ta:mama-kuo:ta-mama.md" \
    "promotion:spring-2026:promo-spring.md" \
    "promotion:grad-2026:promo-grad.md" \
    "promotion:summer-2026:promo-summer.md" \
    "promotion:yearend-2026:promo-yearend.md" \
    "production:ergopro-chair:prod-chair.md" \
    "production:lumidesk-lamp:prod-lamp.md"; do
    IFS=":" read -r tbl title file <<<"$pair"
    bash table_helper.sh "$tbl" create "$title" -f "$SEO_DIR/.tmp/$file" 2>&1 | tee -a "$LOG"
    sleep 1
done
SKIPPED_SEED

# ── 8. run seo-bot — fresh claude -p worker per article ─────────────────
log "launching seo-bot in pane 'bot' (one fresh claude per article)"
tmux send-keys -t "$SESSION:driver" "exec bash" Enter
tmux new-window -t "$SESSION" -n bot -c "$SEO_DIR"
tmux send-keys -t "$SESSION:bot" \
  "bash $SEO_DIR/seo-bot/run.sh 2>&1 | tee ~/seo-bot.out; touch ~/seo-bot.done; tmux kill-window" Enter

# ── 9. wait for seo-bot to finish (max 60min) ────────────────────────────
log "waiting for seo-bot to exit (max 60min)..."
DEADLINE=$(( START_TS + 60 * 60 ))
while [ "$(date +%s)" -lt "$DEADLINE" ]; do
    if [ -f "${HOME}/seo-bot.done" ]; then
        log "seo-bot.done sentinel detected"; break
    fi
    if ! tmux list-windows -t "$SESSION" -F '#{window_name}' 2>/dev/null \
         | grep -q '^bot$'; then
        log "bot pane gone"; break
    fi
    sleep 15
done

# ── 10. verify articles — full 24-combo coverage ─────────────────────────
log "verifying articles table (need all 24 TA×promo×prod combos)"
WS_ID=$(curl -sf "$SEO_API/workspaces" -H "$AUTH" \
        | python3 -c "import sys,json; print(next(w['workspace_id'] for w in json.load(sys.stdin) if w['workspace_name']=='seo-test333'))" \
        2>/dev/null) \
    || fail "could not find workspace seo-test333"

# Need the Title column id to read each article's title (encodes intent)
TITLE_COL=$(curl -sf "$SEO_API/tables/articles?workspace_id=$WS_ID" -H "$AUTH" \
            | python3 -c "import sys,json; t=json.load(sys.stdin); print(next(c['column_id'] for c in t['columns'] if c['name']=='Title'))")

ROWS_JSON=$(curl -sf "$SEO_API/tables/articles/rows?limit=200&workspace_id=$WS_ID" \
            -H "$AUTH")
ROW_COUNT=$(echo "$ROWS_JSON" | python3 -c "import sys,json; print(len(json.load(sys.stdin)))")
log "articles table has $ROW_COUNT row(s) — minimum 24 required"
[ "$ROW_COUNT" -ge 24 ] || fail "expected ≥24 articles, got $ROW_COUNT"

# Verification rule: the article TITLE encodes the intended combo
# (format: "<ta>-<promo>-<prod>"). Parse it. Confirm body mentions
# the intended TA + promo + product. Incidental cross-references are
# allowed (don't penalize). The title is the contract.
rm -f /tmp/seo-fail /tmp/seo-combos
echo "$ROWS_JSON" \
  | python3 -c "
import sys,json
for r in json.load(sys.stdin):
    title=r['row_data'].get('$TITLE_COL','')
    print(r['row_number'], title)
" | while read -r RN TITLE; do
    DOC=$(curl -sf "$SEO_API/tables/articles/rows/$RN/doc?workspace_id=$WS_ID" -H "$AUTH" 2>/dev/null)
    LEN=${#DOC}

    # Parse intended combo from title (a-b-c format).
    # TAs: akai | meiwen | mama-kuo (the last has a hyphen — match longest first)
    INTENT=$(python3 -c "
t='''$TITLE'''
TAS=['mama-kuo','akai','meiwen']
PRS=['spring-2026','grad-2026','summer-2026','yearend-2026']
PDS=['ergopro-chair','lumidesk-lamp']
ta=next((x for x in TAS if t.startswith(x+'-')), '')
rest=t[len(ta)+1:] if ta else ''
pr=next((x for x in PRS if rest.startswith(x+'-')), '')
rest=rest[len(pr)+1:] if pr else ''
pd=rest if rest in PDS else ''
print(f'{ta}|{pr}|{pd}')")
    INT_TA=$(echo "$INTENT" | cut -d'|' -f1)
    INT_PR=$(echo "$INTENT" | cut -d'|' -f2)
    INT_PD=$(echo "$INTENT" | cut -d'|' -f3)

    if [ -z "$INT_TA" ] || [ -z "$INT_PR" ] || [ -z "$INT_PD" ]; then
        log "row=$RN title='$TITLE' could not parse combo from title"
        echo "row=$RN" >> /tmp/seo-fail
        continue
    fi

    # Body must mention the intended TA, promo, prod (any of their aliases).
    HAS_TA=0; HAS_PR=0; HAS_PD=0
    case "$INT_TA" in
      akai)     echo "$DOC" | grep -qiE "akai|阿凱"      && HAS_TA=1 ;;
      meiwen)   echo "$DOC" | grep -qiE "meiwen|美雯"    && HAS_TA=1 ;;
      mama-kuo) echo "$DOC" | grep -qiE "mama|媽媽 *kuo" && HAS_TA=1 ;;
    esac
    case "$INT_PR" in
      spring-2026)  echo "$DOC" | grep -qiE "spring|春季"   && HAS_PR=1 ;;
      grad-2026)    echo "$DOC" | grep -qiE "grad|畢業"     && HAS_PR=1 ;;
      summer-2026)  echo "$DOC" | grep -qiE "summer|夏日"   && HAS_PR=1 ;;
      yearend-2026) echo "$DOC" | grep -qiE "year-?end|年終" && HAS_PR=1 ;;
    esac
    case "$INT_PD" in
      ergopro-chair) echo "$DOC" | grep -qiE "ergopro|chair|mesh"          && HAS_PD=1 ;;
      lumidesk-lamp) echo "$DOC" | grep -qiE "lumidesk|lamp|desk light|燈" && HAS_PD=1 ;;
    esac

    log "row=$RN title=$TITLE len=$LEN ta(int=$INT_TA hit=$HAS_TA) pr(int=$INT_PR hit=$HAS_PR) pd(int=$INT_PD hit=$HAS_PD)"

    if [ "$LEN" -lt 300 ] \
       || [ "$HAS_TA" -ne 1 ] || [ "$HAS_PR" -ne 1 ] || [ "$HAS_PD" -ne 1 ]; then
        log "row $RN failed: body missing intended TA/promo/prod or too short"
        echo "row=$RN" >> /tmp/seo-fail
    else
        echo "$INT_TA|$INT_PR|$INT_PD" >> /tmp/seo-combos
    fi
done

[ ! -f /tmp/seo-fail ] \
    || { log "individual failures: $(wc -l </tmp/seo-fail) row(s)"; rm -f /tmp/seo-fail /tmp/seo-combos; fail "one or more articles missed their intended combo"; }

EXPECTED=$(python3 -c "
for t in ['akai','meiwen','mama-kuo']:
    for p in ['spring-2026','grad-2026','summer-2026','yearend-2026']:
        for d in ['ergopro-chair','lumidesk-lamp']:
            print(f'{t}|{p}|{d}')")

MISSING=$(comm -23 <(echo "$EXPECTED" | sort) <(sort -u /tmp/seo-combos))
GOT_COMBOS=$(sort -u /tmp/seo-combos | wc -l)
log "distinct combos covered: $GOT_COMBOS / 24"
if [ -n "$MISSING" ]; then
    log "MISSING combinations:"
    echo "$MISSING" | while read -r m; do log "  - $m"; done
    rm -f /tmp/seo-combos
    fail "not all 24 combinations covered"
fi
rm -f /tmp/seo-combos

log "=== seo-flow-test PASS — all 24 combos covered ==="
exit 0
