#!/usr/bin/env bash
# run-seo-test.sh — Host-side wrapper for the SEO flow test.
# Reuses the gomoku-baseline snapshot (LC stack already there).

set -euo pipefail

VM_NAME="${VM_NAME:-lattice-flow-test}"
SNAPSHOT="${SNAPSHOT:-gomoku-baseline}"
VM_USER="${VM_USER:-flowtest}"
SSH_KEY="${SSH_KEY:-${HOME}/.ssh/id_ed25519}"
HOST_LOGDIR="${HOST_LOGDIR:-${HOME}/flow-test-logs}"
SESSION="vm-seo-flow"

THIS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FT_ROOT="$(cd "${THIS_DIR}/.." && pwd)"
VM_DRIVER="${FT_ROOT}/vm/run-seo-flow-test.sh"
VM_PROMPT="${FT_ROOT}/vm/seo-test-prompt.md"
VM_SEO="${FT_ROOT}/vm/seo-system"

mkdir -p "$HOST_LOGDIR"
RUN_ID=$(date +%Y%m%d-%H%M%S)
RUN_DIR="${HOST_LOGDIR}/seo-${RUN_ID}"
mkdir -p "$RUN_DIR"

echo "[host] reverting $VM_NAME to snapshot $SNAPSHOT…"
sudo virsh snapshot-revert "$VM_NAME" "$SNAPSHOT" --running

echo "[host] waiting for VM IP via DHCP…"
VM_HOST=""
for i in $(seq 1 60); do
    VM_HOST=$(sudo virsh net-dhcp-leases default 2>/dev/null \
               | awk -v n="$VM_NAME" '$0 ~ n {print $5}' \
               | cut -d/ -f1 | head -1)
    [ -n "$VM_HOST" ] && break
    sleep 2
done
[ -n "$VM_HOST" ] || { echo "[host] no DHCP lease"; exit 1; }
echo "[host] VM IP: $VM_HOST"

echo "[host] waiting for sshd…"
for i in $(seq 1 60); do
    ssh -i "$SSH_KEY" -o StrictHostKeyChecking=no -o ConnectTimeout=2 \
        "${VM_USER}@${VM_HOST}" 'true' 2>/dev/null && break
    sleep 2
    [ "$i" -eq 60 ] && { echo "[host] sshd never came up"; exit 1; }
done
echo "[host] vm online"

echo "[host] staging seo flow test into VM…"
# Stop containers FIRST (so they don't keep writing root-owned files into ~/lc),
# then sudo-rm. Containers have restart-policy=always; just removing files
# without stopping them leaves them in a crash-loop chewing CPU + memory.
ssh -i "$SSH_KEY" -o StrictHostKeyChecking=no "${VM_USER}@${VM_HOST}" '
    if [ -d ~/lc ]; then
        ( cd ~/lc && docker compose down --remove-orphans 2>/dev/null || true )
    fi
    sudo rm -rf ~/flow-test ~/seo ~/lc ~/flow-test.log ~/flow-bugs.md ~/pilot.done ~/pilot.log
    mkdir -p ~/flow-test'
scp -i "$SSH_KEY" -o StrictHostKeyChecking=no -q \
    "$VM_DRIVER" "$VM_PROMPT" "${VM_USER}@${VM_HOST}:flow-test/"
scp -i "$SSH_KEY" -o StrictHostKeyChecking=no -q -r \
    "$VM_SEO" "${VM_USER}@${VM_HOST}:flow-test/seo-system"
ssh -i "$SSH_KEY" -o StrictHostKeyChecking=no "${VM_USER}@${VM_HOST}" \
    'chmod +x ~/flow-test/run-seo-flow-test.sh ~/flow-test/seo-system/*.sh'
echo "[host] staged"

tmux kill-session -t "$SESSION" 2>/dev/null || true
tmux new-session -d -s "$SESSION" -n driver
echo "[host] tmux: tmux attach -t $SESSION"
echo "[host] inside the VM: tmux attach -t flow"

tmux send-keys -t "$SESSION:driver" \
  "ssh -i $SSH_KEY -tt ${VM_USER}@${VM_HOST} 'bash \$HOME/flow-test/run-seo-flow-test.sh 2>&1'; echo '[exit]'; read" Enter

echo "[host] waiting for driver to finish (max 60min)…"
DEADLINE=$(( $(date +%s) + 60 * 60 ))
while [ "$(date +%s)" -lt "$DEADLINE" ]; do
    if ssh -i "$SSH_KEY" -o ConnectTimeout=3 "${VM_USER}@${VM_HOST}" \
         'grep -qE "seo-flow-test (PASS|FAIL)" "$HOME/flow-test.log" 2>/dev/null'; then
        echo "[host] driver wrote PASS/FAIL marker"
        break
    fi
    sleep 30
done

echo "[host] copying logs…"
scp -i "$SSH_KEY" "${VM_USER}@${VM_HOST}:flow-test.log" "$RUN_DIR/" 2>/dev/null || true
scp -i "$SSH_KEY" "${VM_USER}@${VM_HOST}:pilot.log"     "$RUN_DIR/" 2>/dev/null || true
scp -i "$SSH_KEY" "${VM_USER}@${VM_HOST}:flow-bugs.md"  "$RUN_DIR/" 2>/dev/null || true

echo "[host] artifacts in: $RUN_DIR"
ls -la "$RUN_DIR" || true
echo
if grep -q "seo-flow-test PASS" "$RUN_DIR/flow-test.log" 2>/dev/null; then
    echo "[host] ✅ PASS"
    exit 0
else
    echo "[host] ❌ FAIL — see $RUN_DIR for logs"
    [ -f "$RUN_DIR/flow-bugs.md" ] && echo "[host] flow-bugs.md:" && cat "$RUN_DIR/flow-bugs.md"
    exit 1
fi
