#!/usr/bin/env bash
# run-test.sh — Host-side wrapper for the LatticeCast flow test.
#
# Usage: ./run-test.sh
#
# Reverts the KVM to 'gomoku-baseline', resolves the VM IP from the
# default libvirt network DHCP leases, scp's the driver + gomoku seed
# into the VM, then ssh's in and runs the driver. After the driver
# exits, copies /var/log/flow-test.log + ~/flow-bugs.md back to host.

set -euo pipefail

VM_NAME="${VM_NAME:-lattice-flow-test}"
SNAPSHOT="${SNAPSHOT:-gomoku-baseline}"
VM_USER="${VM_USER:-flowtest}"
SSH_KEY="${SSH_KEY:-${HOME}/.ssh/id_ed25519}"
HOST_LOGDIR="${HOST_LOGDIR:-${HOME}/flow-test-logs}"
SESSION="vm-flow"

THIS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FT_ROOT="$(cd "${THIS_DIR}/.." && pwd)"            # .../.tmp/flow-test
VM_DRIVER="${FT_ROOT}/vm/run-flow-test.sh"
VM_PROMPT="${FT_ROOT}/vm/test-prompt.md"
VM_GOMOKU="${FT_ROOT}/vm/gomoku-half"

mkdir -p "$HOST_LOGDIR"
RUN_ID=$(date +%Y%m%d-%H%M%S)
RUN_DIR="${HOST_LOGDIR}/run-${RUN_ID}"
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
[ -n "$VM_HOST" ] || { echo "[host] no DHCP lease found"; exit 1; }
echo "[host] VM IP: $VM_HOST"

echo "[host] waiting for sshd…"
for i in $(seq 1 60); do
    ssh -i "$SSH_KEY" -o StrictHostKeyChecking=no -o ConnectTimeout=2 \
        "${VM_USER}@${VM_HOST}" 'true' 2>/dev/null && break
    sleep 2
    [ "$i" -eq 60 ] && { echo "[host] sshd never came up"; exit 1; }
done
echo "[host] vm online"

echo "[host] staging driver + gomoku seed into VM (~/flow-test/)…"
ssh -i "$SSH_KEY" -o StrictHostKeyChecking=no "${VM_USER}@${VM_HOST}" '
    if [ -d ~/lc ]; then
        ( cd ~/lc && docker compose down --remove-orphans 2>/dev/null || true )
    fi
    sudo rm -rf ~/flow-test ~/lc ~/gomoku ~/flow-test.log ~/flow-bugs.md
    mkdir -p ~/flow-test'
scp -i "$SSH_KEY" -o StrictHostKeyChecking=no -q \
    "$VM_DRIVER" "$VM_PROMPT" "${VM_USER}@${VM_HOST}:flow-test/"
scp -i "$SSH_KEY" -o StrictHostKeyChecking=no -q -r \
    "$VM_GOMOKU" "${VM_USER}@${VM_HOST}:flow-test/gomoku-half"
ssh -i "$SSH_KEY" -o StrictHostKeyChecking=no "${VM_USER}@${VM_HOST}" \
    'chmod +x ~/flow-test/run-flow-test.sh'
echo "[host] staged"

# Tmux session for live observation
tmux kill-session -t "$SESSION" 2>/dev/null || true
tmux new-session -d -s "$SESSION" -n driver
echo "[host] tmux session: tmux attach -t $SESSION"
echo "[host] inside the VM you'll find another tmux session: tmux attach -t flow"

# Run the driver via ssh inside the host tmux pane
tmux send-keys -t "$SESSION:driver" \
  "ssh -i $SSH_KEY -tt ${VM_USER}@${VM_HOST} 'bash \$HOME/flow-test/run-flow-test.sh 2>&1'; echo '[exit]'; read" Enter

# Block until driver writes its final marker (max 4h)
echo "[host] waiting for driver to finish (max 4h)…"
DEADLINE=$(( $(date +%s) + 4 * 3600 ))
while [ "$(date +%s)" -lt "$DEADLINE" ]; do
    if ssh -i "$SSH_KEY" -o ConnectTimeout=3 "${VM_USER}@${VM_HOST}" \
         'grep -qE "flow-test (PASS|FAIL)" "$HOME/flow-test.log" 2>/dev/null'; then
        echo "[host] driver wrote PASS/FAIL marker"
        break
    fi
    sleep 30
done

# Copy artifacts back
echo "[host] copying logs…"
scp -i "$SSH_KEY" "${VM_USER}@${VM_HOST}:flow-test.log" "$RUN_DIR/" 2>/dev/null || true
scp -i "$SSH_KEY" "${VM_USER}@${VM_HOST}:flow-bugs.md"  "$RUN_DIR/" 2>/dev/null || true
scp -i "$SSH_KEY" -r "${VM_USER}@${VM_HOST}:lc/.tmp/out" "$RUN_DIR/orchestrator-out" 2>/dev/null || true

# Show summary
echo "[host] artifacts in: $RUN_DIR"
ls -la "$RUN_DIR" || true
echo
if grep -q "flow-test PASS" "$RUN_DIR/flow-test.log" 2>/dev/null; then
    echo "[host] ✅ PASS"
    exit 0
else
    echo "[host] ❌ FAIL — see $RUN_DIR for logs"
    [ -f "$RUN_DIR/flow-bugs.md" ] && echo "[host] flow-bugs.md follows:" && cat "$RUN_DIR/flow-bugs.md"
    exit 1
fi
