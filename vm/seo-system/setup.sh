#!/usr/bin/env bash
set -euo pipefail

# Setup workspace + tables from config.sh
# Usage: ./setup.sh

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "${SCRIPT_DIR}/config.sh"

API="${SEO_API}"
AUTH="Authorization: Bearer ${SEO_USER}"

# 0. Ensure scripts are executable
chmod +x "${SCRIPT_DIR}/config.sh" "${SCRIPT_DIR}/get_context.sh" "${SCRIPT_DIR}/table_helper.sh"

# 1. Check API is running
if ! curl -sf "${API}/status" | grep -q '"ok"'; then
  echo "❌ LatticeCast is not running. Start it first:"
  echo "   docker compose up -d"
  exit 1
fi
echo "✓ API is running"

# 2. Ensure user exists
curl -sf "${API}/login/me" -H "${AUTH}" > /dev/null
echo "✓ User '${SEO_USER}' ready"

# 3. Create workspace
WORKSPACE_RESPONSE=$(curl -sf -X POST "${API}/workspaces" \
  -H "${AUTH}" \
  -H "Content-Type: application/json" \
  -d "{\"workspace_name\": \"${SEO_WORKSPACE}\"}" 2>&1) || true

if echo "${WORKSPACE_RESPONSE}" | grep -q "workspace_id"; then
  WORKSPACE_ID=$(echo "${WORKSPACE_RESPONSE}" | python3 -c "import sys,json; print(json.load(sys.stdin)['workspace_id'])")
  echo "✓ Workspace '${SEO_WORKSPACE}' created (${WORKSPACE_ID})"
else
  WORKSPACE_ID=$(curl -sf "${API}/workspaces" -H "${AUTH}" | \
    python3 -c "
import sys, json
ws = json.load(sys.stdin)
match = next((w for w in ws if w['workspace_name'] == '${SEO_WORKSPACE}'), None)
if match: print(match['workspace_id'])
else: print('NOT_FOUND')
")
  if [ "${WORKSPACE_ID}" = "NOT_FOUND" ]; then
    echo "❌ Failed to create or find workspace '${SEO_WORKSPACE}'"
    exit 1
  fi
  echo "✓ Workspace '${SEO_WORKSPACE}' already exists (${WORKSPACE_ID})"
fi

# 4. Create tables
for TABLE in "${SEO_TABLES[@]}"; do
  RESULT=$(curl -sf -X POST "${API}/tables" \
    -H "${AUTH}" \
    -H "Content-Type: application/json" \
    -d "{\"table_id\": \"${TABLE}\", \"workspace_id\": \"${WORKSPACE_ID}\"}" 2>&1) || true

  if echo "${RESULT}" | grep -q "table_id"; then
    echo "✓ Table '${TABLE}' created"
  else
    echo "⏭️  Table '${TABLE}' already exists"
  fi
done

echo ""
echo "✅ Done! Workspace: ${SEO_WORKSPACE}"
echo "   Tables: ${SEO_TABLES[*]}"
echo "   URL: http://localhost:13491/${WORKSPACE_ID}"
