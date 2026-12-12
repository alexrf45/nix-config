#!/bin/bash
# kali-firstboot.sh — runs ONCE as root on the golden Kali image's first boot
# (injected by `lab provision kali` via virt-customize --firstboot). It layers
# the i3 desktop (vm-bootstrap) + the SCRT security toolkit onto the stock Kali
# image, then powers the VM off so the result becomes the clean golden image.
#
# Both repos are pinned by ref in /etc/lab-provision.env, written by `lab`.
# Everything runs as the unprivileged LAB_USER (default kali); apt/system steps
# use sudo, which that user gets passwordless for the duration (SCRT's model).
set -euo pipefail

# Mirror all output to the serial port so the host can tail the progress log
# (Kali's own console is graphical; nothing else reaches ttyS0 on its own).
if [ -w /dev/ttyS0 ]; then
  exec > >(tee /dev/ttyS0) 2>&1
fi

# shellcheck disable=SC1091
[ -f /etc/lab-provision.env ] && . /etc/lab-provision.env

LAB_USER="${LAB_USER:-kali}"
VM_BOOTSTRAP_REPO="${VM_BOOTSTRAP_REPO:-https://github.com/alexrf45/vm-bootstrap.git}"
VM_BOOTSTRAP_REF="${VM_BOOTSTRAP_REF:-main}"
SCRT_REPO="${SCRT_REPO:-https://github.com/alexrf45/SCRT.git}"
SCRT_REF="${SCRT_REF:-main}"

log() { echo "[lab-provision] $*"; }

# Passwordless sudo for the lab user (matches the SCRT container model; it is a
# throwaway research VM). Written to a drop-in so it is easy to see / remove.
printf 'ALL ALL=(ALL) NOPASSWD:ALL\n' >/etc/sudoers.d/90-lab-nopasswd
chmod 440 /etc/sudoers.d/90-lab-nopasswd
sed -i "s/ALL ALL/${LAB_USER} ALL/" /etc/sudoers.d/90-lab-nopasswd

run_as_user() {
  runuser -l "$LAB_USER" -c "$1"
}

log "waiting for network"
for _ in $(seq 1 30); do
  getent hosts github.com >/dev/null 2>&1 && break
  sleep 2
done

log "i3 desktop + dev base (vm-bootstrap @ ${VM_BOOTSTRAP_REF})"
run_as_user "
  set -e
  rm -rf ~/.lab-bootstrap/vm-bootstrap
  git clone --depth 1 --branch '${VM_BOOTSTRAP_REF}' '${VM_BOOTSTRAP_REPO}' ~/.lab-bootstrap/vm-bootstrap \
    || git clone '${VM_BOOTSTRAP_REPO}' ~/.lab-bootstrap/vm-bootstrap
  cd ~/.lab-bootstrap/vm-bootstrap/debian
  git checkout '${VM_BOOTSTRAP_REF}' 2>/dev/null || true
  bash ./install.sh
"

log "SCRT security toolkit (@ ${SCRT_REF})"
run_as_user "
  set -e
  rm -rf ~/.lab-bootstrap/scrt
  git clone --depth 1 --branch '${SCRT_REF}' '${SCRT_REPO}' ~/.lab-bootstrap/scrt \
    || git clone '${SCRT_REPO}' ~/.lab-bootstrap/scrt
  cd ~/.lab-bootstrap/scrt
  git checkout '${SCRT_REF}' 2>/dev/null || true
  chmod +x sources/*.sh
  ./sources/0-base.sh
  ./sources/1-tools.sh
  ./sources/2-tools.sh
"

# Default the greeter session to i3 for the lab user.
log "pinning i3 as the default session"
if command -v i3 >/dev/null 2>&1; then
  mkdir -p /var/lib/AccountsService/users
  cat >"/var/lib/AccountsService/users/${LAB_USER}" <<EOF
[User]
Session=i3
XSession=i3
SystemAccount=false
EOF
fi

log "guest integration services"
systemctl enable qemu-guest-agent 2>/dev/null || true
systemctl enable spice-vdagentd 2>/dev/null || true

# Mount helper for the virtiofs --workspace share (lab shares ~/labs/<name>).
install -d -m0755 /etc/profile.d
cat >/etc/profile.d/lab-workspace.sh <<'EOF'
# `ws` — mount the lab virtiofs workspace share at /mnt/ws
ws() { sudo mkdir -p /mnt/ws && sudo mount -t virtiofs workspace /mnt/ws && cd /mnt/ws || return; }
EOF

log "provisioning complete — powering off to seal the golden image"
rm -f /etc/lab-provision.env
systemctl poweroff
