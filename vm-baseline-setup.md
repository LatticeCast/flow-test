# KVM Baseline Setup — One-Time Manual Steps

This produces the `gomoku-baseline` snapshot that `host/run-test.sh`
reverts to. You only do this once (or whenever the baseline meaningfully
drifts — new claude CLI version, new docker version, new seed source).

The host running KVM is the developer machine. The guest is a single
Ubuntu 24.04 LTS VM named `lattice-flow-test`.

## 1. Host prereqs

```bash
sudo apt install qemu-kvm libvirt-daemon-system virt-manager virtinst \
                 libvirt-clients bridge-utils
sudo usermod -aG libvirt,kvm "$USER"   # log out / back in after
```

Verify:
```bash
virsh list --all
```

## 2. Create the VM

Allocate generously — claude-bot + docker + browser + 2 workers eats
RAM:

```bash
virt-install \
  --name lattice-flow-test \
  --memory 16384 \
  --vcpus 6 \
  --disk size=80,format=qcow2,path=/var/lib/libvirt/images/lattice-flow-test.qcow2 \
  --os-variant ubuntu24.04 \
  --network network=default \
  --graphics none \
  --console pty,target_type=serial \
  --location 'http://archive.ubuntu.com/ubuntu/dists/noble/main/installer-amd64/' \
  --extra-args 'console=ttyS0,115200n8 serial'
```

During install:
- User: `flowtest` (matches `VM_USER` default in `run-test.sh`).
- Enable SSH server.
- Skip snap dependencies you don't want.

Note the VM's IP and put it in `~/.ssh/config` or set `VM_HOST` env var
when running `host/run-test.sh`.

## 3. Inside the VM — install dependencies

ssh in as `flowtest` and run:

```bash
sudo apt update && sudo apt install -y \
    git curl wget tmux jq python3-pip python3-venv \
    docker.io docker-compose-plugin \
    build-essential

sudo usermod -aG docker flowtest   # log out / back in

# Node 20 (claude CLI prereq)
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt install -y nodejs

# Claude Code CLI
sudo npm install -g @anthropic-ai/claude-code
```

Verify:
```bash
claude --version
docker compose version
git --version
tmux -V
```

## 4. Log in `claude` (interactive — must be done from inside the VM)

```bash
claude
# follow OAuth prompt: open the URL on host browser, paste token back
```

Confirm login persists:
```bash
ls ~/.claude/                # should have credentials cached
claude --version             # no auth prompt
```

This is the snapshot point that gives us "claude code login already" —
re-doing OAuth on every test run would be a non-starter.

## 5. Stage the gomoku-half seed

Copy the seed source into the VM at a known path. From the host:

```bash
scp -r .tmp/flow-test/vm/gomoku-half flowtest@<vm-ip>:/tmp/
ssh flowtest@<vm-ip> 'sudo mv /tmp/gomoku-half /opt/ && sudo chown -R root:root /opt/gomoku-half'
```

Critically, `/opt/gomoku-half/` has **no `.git`** — the pilot Claude
must `git init` it.

## 6. Stage the driver script

```bash
scp .tmp/flow-test/vm/run-flow-test.sh flowtest@<vm-ip>:/tmp/
scp .tmp/flow-test/vm/test-prompt.md  flowtest@<vm-ip>:/tmp/

ssh flowtest@<vm-ip> 'sudo install -m 0755 /tmp/run-flow-test.sh /usr/local/bin/run-flow-test.sh && \
                      sudo install -m 0644 /tmp/test-prompt.md /usr/local/share/test-prompt.md && \
                      sudo visudo -f /etc/sudoers.d/flowtest <<<"flowtest ALL=(ALL) NOPASSWD: /usr/local/bin/run-flow-test.sh"'
```

## 7. SSH key — passwordless from host

```bash
ssh-copy-id -i ~/.ssh/id_ed25519.pub flowtest@<vm-ip>
ssh flowtest@<vm-ip> 'true'   # must succeed without prompt
```

## 8. Smoke test before snapshotting

ssh in and run the driver once interactively to make sure it works
end-to-end. If it doesn't, fix and rerun — once the snapshot exists
you'll be reverting to whatever broken state you snapshotted.

```bash
ssh flowtest@<vm-ip>
sudo /usr/local/bin/run-flow-test.sh
# wait for completion — confirm flow-test PASS in /var/log/flow-test.log
```

If PASS → continue to step 9. If FAIL → fix the script, restart, retest.

## 9. Reset the VM to a clean state, THEN snapshot

After the smoke run, reset to clean baseline state — pilot must always
start from "no git repo in ~/gomoku, no clone of ~/lc":

```bash
ssh flowtest@<vm-ip>
docker compose -f ~/lc/docker-compose.yml down -v 2>/dev/null || true
rm -rf ~/lc ~/gomoku ~/flow-bugs.md
sudo rm -f /var/log/flow-test.log
tmux kill-server 2>/dev/null || true
exit
```

Power off cleanly:
```bash
ssh flowtest@<vm-ip> 'sudo shutdown -h now'
# wait until `virsh list` shows it shut off
```

## 10. Create the snapshot

```bash
virsh snapshot-create-as \
    --domain lattice-flow-test \
    --name gomoku-baseline \
    --description "ubuntu24 + docker + node20 + claude CLI logged in + /opt/gomoku-half + driver script" \
    --atomic
```

Verify:
```bash
virsh snapshot-list lattice-flow-test
```

## 11. Test the revert flow

```bash
virsh start lattice-flow-test            # bring up first
cd .tmp/flow-test/host
./run-test.sh
```

This should snapshot-revert, run the full flow, and report PASS.

## When to refresh the baseline

- **Always**: claude CLI major version bump, ubuntu LTS bump.
- **Probably**: docker engine major bump, new node major.
- **Sometimes**: `/opt/gomoku-half/` content drift (you changed the
  seed). In that case just stage the new seed and re-snapshot — no
  need to redo claude login.

To delete the old snapshot:

```bash
virsh snapshot-delete lattice-flow-test gomoku-baseline
```
