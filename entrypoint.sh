#!/usr/bin/env bash
# entrypoint.sh – Launch a LoongArch64 virtual machine inside a CI container.
#
# This script uses QEMU *system* emulation (qemu-system-loongarch64), which
# does NOT require privileged Docker access or host-side binfmt_misc registration.
# It is the recommended approach when docker run --privileged is not available.
#
# Required environment variables (or defaults):
#   IMAGE_URL        – URL to download the qcow2 disk image (optional if IMAGE_FILE exists)
#   IMAGE_FILE       – Local path for the disk image  (default: /work/loongarch.qcow2)
#   MEMORY           – RAM for the VM in MB            (default: 4096)
#   SMP              – Number of virtual CPUs           (default: 4)
#   SSH_FORWARD_PORT – Host port forwarded to VM :22   (default: 2222)
#   BOOT_TIMEOUT     – Seconds to wait for SSH         (default: 300)

set -euo pipefail

IMAGE_URL="${IMAGE_URL:-}"
IMAGE_FILE="${IMAGE_FILE:-/work/loongarch.qcow2}"
MEMORY="${MEMORY:-4096}"
SMP="${SMP:-4}"
SSH_FORWARD_PORT="${SSH_FORWARD_PORT:-2222}"
BOOT_TIMEOUT="${BOOT_TIMEOUT:-300}"

# ── Sanity check ─────────────────────────────────────────────────────────────
if ! command -v qemu-system-loongarch64 >/dev/null 2>&1; then
  echo "ERROR: qemu-system-loongarch64 is not installed or not in PATH" >&2
  exit 1
fi

mkdir -p /work

# ── Download disk image if not already present ───────────────────────────────
if [ -n "${IMAGE_URL}" ] && [ ! -f "${IMAGE_FILE}" ]; then
  echo "Downloading LoongArch64 image from: ${IMAGE_URL}"
  curl -fSL "${IMAGE_URL}" -o "${IMAGE_FILE}"
fi

if [ ! -f "${IMAGE_FILE}" ]; then
  echo "ERROR: Disk image not found: ${IMAGE_FILE}" >&2
  echo "       Set IMAGE_URL to download it, or mount IMAGE_FILE into the container." >&2
  exit 1
fi

# ── Start the VM ─────────────────────────────────────────────────────────────
echo "Starting LoongArch64 VM (memory=${MEMORY}M, smp=${SMP}, ssh_port=${SSH_FORWARD_PORT}) …"

qemu-system-loongarch64 \
  -M virt \
  -cpu la464 \
  -m "${MEMORY}" \
  -smp "${SMP}" \
  -nographic \
  -drive  file="${IMAGE_FILE}",if=virtio,format=qcow2 \
  -device virtio-net-device,netdev=net0 \
  -netdev user,id=net0,hostfwd=tcp::"${SSH_FORWARD_PORT}"-:22 \
  > /work/vm.log 2>&1 &

QEMU_PID=$!

# ── Cleanup on exit ───────────────────────────────────────────────────────────
cleanup() {
  echo "Shutting down VM (PID ${QEMU_PID}) …"
  kill "${QEMU_PID}" >/dev/null 2>&1 || true
}
trap cleanup EXIT

# ── Wait for SSH to become available ─────────────────────────────────────────
echo "Waiting up to ${BOOT_TIMEOUT}s for SSH on 127.0.0.1:${SSH_FORWARD_PORT} …"
elapsed=0
while [ "${elapsed}" -lt "${BOOT_TIMEOUT}" ]; do
  if nc -z 127.0.0.1 "${SSH_FORWARD_PORT}" >/dev/null 2>&1; then
    echo "SSH is up after ${elapsed}s."
    break
  fi
  sleep 1
  elapsed=$(( elapsed + 1 ))
done

if ! nc -z 127.0.0.1 "${SSH_FORWARD_PORT}" >/dev/null 2>&1; then
  echo "ERROR: VM did not become ready within ${BOOT_TIMEOUT}s." >&2
  echo "──── VM serial log (last 50 lines) ────" >&2
  tail -n 50 /work/vm.log >&2 || true
  exit 1
fi

echo "VM is ready. SSH into it with:"
echo "  ssh -p ${SSH_FORWARD_PORT} <user>@127.0.0.1"
echo ""
echo "Waiting for QEMU process to exit …"
wait "${QEMU_PID}"
