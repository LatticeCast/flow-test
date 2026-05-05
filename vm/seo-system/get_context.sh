#!/usr/bin/env bash
set -euo pipefail

# Fetch all rows from TA, promotion, production tables and output as context
# Usage: ./get_context.sh

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
HELPER="${SCRIPT_DIR}/table_helper.sh"

echo "=== TA (Target Audience) ==="
echo ""
TITLES=$("${HELPER}" ta list 2>/dev/null) || true
while IFS= read -r line; do
  TITLE=$(echo "${line}" | sed 's/^[[:space:]]*[0-9]*[[:space:]]*//')
  [ -z "${TITLE}" ] && continue
  [ "${TITLE}" = "(untitled)" ] && continue
  "${HELPER}" ta read "${TITLE}" 2>/dev/null
  echo ""
done <<< "${TITLES}"

echo "=== Promotion (檔期) ==="
echo ""
TITLES=$("${HELPER}" promotion list 2>/dev/null) || true
while IFS= read -r line; do
  TITLE=$(echo "${line}" | sed 's/^[[:space:]]*[0-9]*[[:space:]]*//')
  [ -z "${TITLE}" ] && continue
  [ "${TITLE}" = "(untitled)" ] && continue
  "${HELPER}" promotion read "${TITLE}" 2>/dev/null
  echo ""
done <<< "${TITLES}"

echo "=== Production (產品) ==="
echo ""
TITLES=$("${HELPER}" production list 2>/dev/null) || true
while IFS= read -r line; do
  TITLE=$(echo "${line}" | sed 's/^[[:space:]]*[0-9]*[[:space:]]*//')
  [ -z "${TITLE}" ] && continue
  [ "${TITLE}" = "(untitled)" ] && continue
  "${HELPER}" production read "${TITLE}" 2>/dev/null
  echo ""
done <<< "${TITLES}"
