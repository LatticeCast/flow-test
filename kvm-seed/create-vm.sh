#!/usr/bin/env bash
# Boot lattice-flow-test from the cloud image + cloud-init seed.
set -euo pipefail

VM_NAME=lattice-flow-test
IMG_DIR=/var/lib/libvirt/images
CLOUD_IMG="$IMG_DIR/noble-server-cloudimg-amd64.img"
DISK="$IMG_DIR/${VM_NAME}.qcow2"
SEED_DST="$IMG_DIR/${VM_NAME}-seed.iso"
SEED_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/seed.iso"

[ -f "$CLOUD_IMG" ] || { echo "missing $CLOUD_IMG"; exit 1; }
[ -f "$SEED_SRC" ]  || { echo "missing $SEED_SRC";  exit 1; }

# Tear down prior VM (idempotent baseline build)
if sudo virsh dominfo "$VM_NAME" >/dev/null 2>&1; then
    sudo virsh destroy "$VM_NAME" 2>/dev/null || true
    sudo virsh undefine "$VM_NAME" --remove-all-storage --snapshots-metadata --nvram 2>/dev/null || true
fi

# Backed by the cloud image; resize to 60G
sudo cp --reflink=auto "$CLOUD_IMG" "$DISK"
sudo qemu-img resize "$DISK" 60G
sudo cp "$SEED_SRC" "$SEED_DST"
sudo chown libvirt-qemu:kvm "$DISK" "$SEED_DST" 2>/dev/null || true

sudo virt-install \
    --name "$VM_NAME" \
    --memory 10240 \
    --vcpus 3 \
    --disk "path=$DISK,format=qcow2,bus=virtio" \
    --disk "path=$SEED_DST,device=cdrom" \
    --os-variant ubuntu24.04 \
    --network network=default,model=virtio \
    --graphics none \
    --console pty,target_type=serial \
    --import \
    --noautoconsole

sudo virsh list --all
