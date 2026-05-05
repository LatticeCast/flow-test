#!/usr/bin/env bash
set -euo pipefail

# Usage:
#   ./table_helper.sh <table> list
#   ./table_helper.sh <table> create <title> <content>
#   ./table_helper.sh <table> create <title> -f <file>
#   ./table_helper.sh <table> read   <title>
#   ./table_helper.sh <table> update <title> <content>
#   ./table_helper.sh <table> update <title> -f <file>
#
# Examples:
#   ./table_helper.sh ta         list
#   ./table_helper.sh ta         create "ice-cream-girl" -f .tmp/ice-cream-girl.md
#   ./table_helper.sh promotion  create "2026-april" "# 四月檔期 ..."
#   ./table_helper.sh production read   "香水553"
#   ./table_helper.sh articles   update "seo-guide-1" -f .tmp/seo-guide-1.md

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "${SCRIPT_DIR}/config.sh"

API="${SEO_API}"
USER="${SEO_USER}"
AUTH="Authorization: Bearer ${USER}"

[ $# -lt 2 ] && {
  echo "Usage: $0 <table> <list|create|read|update> [title] [content | -f file]"
  exit 1
}

TABLE_ID="$1"; ACTION="$2"; TITLE="${3:-}"; CONTENT="${4:-}"; FILE_FLAG="${5:-}"

# Support -f <file> for content
if [ "${CONTENT}" = "-f" ] && [ -n "${FILE_FLAG}" ]; then
  [ ! -f "${FILE_FLAG}" ] && { echo "❌ File not found: ${FILE_FLAG}"; exit 1; }
  CONTENT="__FILE__:${FILE_FLAG}"
fi

# Get title column_id
TITLE_COL_ID=$(curl -sf "${API}/tables/${TABLE_ID}" -H "${AUTH}" | \
  python3 -c "import sys,json; t=json.load(sys.stdin); print(next((c['column_id'] for c in t['columns'] if c['name']=='Title'),''))")

[ -z "${TITLE_COL_ID}" ] && { echo "❌ Table '${TABLE_ID}' not found"; exit 1; }

# Find row_number by title
find_row() {
  curl -sf "${API}/tables/${TABLE_ID}/rows" -H "${AUTH}" | \
    python3 -c "import sys,json;rows=json.load(sys.stdin);r=next((r for r in rows if r.get('row_data',{}).get('${TITLE_COL_ID}')=='${TITLE}'),None);print(r['row_number'] if r else '')"
}

case "${ACTION}" in
  list)
    curl -sf "${API}/tables/${TABLE_ID}/rows" -H "${AUTH}" | \
      python3 -c "
import sys,json
rows=json.load(sys.stdin)
col='${TITLE_COL_ID}'
for r in rows:
    title=r.get('row_data',{}).get(col,'(untitled)')
    print(f\"  {r['row_number']:>4}  {title}\")
"
    ;;
  create)
    [ -z "${CONTENT}" ] && { echo "❌ content required (inline or -f <file>)"; exit 1; }
    ROW=$(curl -sf -X POST "${API}/tables/${TABLE_ID}/rows" \
      -H "${AUTH}" -H "Content-Type: application/json" \
      -d "{\"row_data\":{\"${TITLE_COL_ID}\":\"${TITLE}\"}}")
    ROW_NUM=$(echo "${ROW}" | python3 -c "import sys,json;print(json.load(sys.stdin)['row_number'])")
    if [[ "${CONTENT}" == __FILE__:* ]]; then
      curl -sf -X PUT "${API}/tables/${TABLE_ID}/rows/${ROW_NUM}/doc" \
        -H "${AUTH}" -H "Content-Type: text/plain" --data-binary "@${CONTENT#__FILE__:}" > /dev/null
    else
      curl -sf -X PUT "${API}/tables/${TABLE_ID}/rows/${ROW_NUM}/doc" \
        -H "${AUTH}" -H "Content-Type: text/plain" -d "${CONTENT}" > /dev/null
    fi
    echo "✓ [${TABLE_ID}] Created row ${ROW_NUM}: '${TITLE}'"
    ;;
  read)
    ROW_NUM=$(find_row)
    [ -z "${ROW_NUM}" ] && { echo "❌ No row '${TITLE}' in ${TABLE_ID}"; exit 1; }
    echo "--- [${TABLE_ID}] Row ${ROW_NUM}: ${TITLE} ---"
    curl -sf "${API}/tables/${TABLE_ID}/rows/${ROW_NUM}/doc" -H "${AUTH}"
    echo ""
    ;;
  update)
    [ -z "${CONTENT}" ] && { echo "❌ content required (inline or -f <file>)"; exit 1; }
    ROW_NUM=$(find_row)
    [ -z "${ROW_NUM}" ] && { echo "❌ No row '${TITLE}' in ${TABLE_ID}"; exit 1; }
    if [[ "${CONTENT}" == __FILE__:* ]]; then
      curl -sf -X PUT "${API}/tables/${TABLE_ID}/rows/${ROW_NUM}/doc" \
        -H "${AUTH}" -H "Content-Type: text/plain" --data-binary "@${CONTENT#__FILE__:}" > /dev/null
    else
      curl -sf -X PUT "${API}/tables/${TABLE_ID}/rows/${ROW_NUM}/doc" \
        -H "${AUTH}" -H "Content-Type: text/plain" -d "${CONTENT}" > /dev/null
    fi
    echo "✓ [${TABLE_ID}] Updated row ${ROW_NUM}: '${TITLE}'"
    ;;
  *) echo "❌ Unknown action: ${ACTION}"; exit 1 ;;
esac
