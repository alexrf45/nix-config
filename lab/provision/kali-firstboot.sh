#!/bin/bash
# kali-firstboot.sh — runs ONCE as root on the golden Kali image's first boot
# (injected by `lab provision kali` via virt-customize --firstboot). It layers
# the i3 desktop (vm-bootstrap) + the SCRT security toolkit onto the stock Kali
# image, then powers the VM off so the result becomes the clean golden image.
#
# Both repos are pinned by ref in /etc/lab-provision.env, written by `lab`.
# Everything runs as the unprivileged LAB_USER (default kali); apt/system steps
# use sudo, which that user gets passwordless for the duration (SCRT's model).
set -Eeuo pipefail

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

# A half-baked golden must not look provisioned: leave a marker either way and
# always power off, so the host stops waiting and can tell the two apart.
MARKER=/var/log/lab-provision.ok
FAILMARK=/var/log/lab-provision.failed
rm -f "$MARKER" "$FAILMARK"
fail() {
  log "FAILED at line $1 — the golden is half-baked, fix and re-run lab provision"
  printf 'failed at line %s (%s) vm-bootstrap=%s scrt=%s\n' \
    "$1" "$(date -Is)" "$VM_BOOTSTRAP_REF" "$SCRT_REF" >"$FAILMARK" 2>/dev/null || true
  sync
  sleep 2
  systemctl poweroff
}
trap 'fail $LINENO' ERR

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

# Kali is rolling: the stock image lags the mirror badly (~1500 packages) and a
# bare `apt-get install` refuses to pull the newer deps it needs — upgrade first.
log "upgrading the base image (kali-rolling)"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -y -o Dpkg::Options::=--force-confold -o Dpkg::Options::=--force-confdef full-upgrade

# Both repos are fetched up front: vm-bootstrap takes the shell config
# (resources/zsh, starship, tmux) out of the SCRT checkout via SCRT_DIR.
log "fetching vm-bootstrap @ ${VM_BOOTSTRAP_REF} + SCRT @ ${SCRT_REF}"
run_as_user "
  set -e
  rm -rf ~/.lab-bootstrap/vm-bootstrap ~/.lab-bootstrap/scrt ~/.tools
  git clone --depth 1 --branch '${VM_BOOTSTRAP_REF}' '${VM_BOOTSTRAP_REPO}' ~/.lab-bootstrap/vm-bootstrap \
    || git clone '${VM_BOOTSTRAP_REPO}' ~/.lab-bootstrap/vm-bootstrap
  git clone --depth 1 --branch '${SCRT_REF}' '${SCRT_REPO}' ~/.lab-bootstrap/scrt \
    || git clone '${SCRT_REPO}' ~/.lab-bootstrap/scrt
  cd ~/.lab-bootstrap/scrt
  git checkout '${SCRT_REF}' 2>/dev/null || true
"

log "i3 desktop + dev base (vm-bootstrap @ ${VM_BOOTSTRAP_REF}, shell from SCRT)"
run_as_user "
  set -e
  export DEBIAN_FRONTEND=noninteractive
  export SCRT_DIR=\$HOME/.lab-bootstrap/scrt
  cd ~/.lab-bootstrap/vm-bootstrap/debian
  git checkout '${VM_BOOTSTRAP_REF}' 2>/dev/null || true
  bash ./install.sh
"

log "SCRT security toolkit (@ ${SCRT_REF})"
run_as_user "
  set -e
  export DEBIAN_FRONTEND=noninteractive
  cd ~/.lab-bootstrap/scrt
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

# The virtiofs --workspace share (lab shares ~/labs/<name>) mounts itself at
# boot; nofail keeps a VM started without --workspace bootable.
log "wiring the virtiofs workspace share into fstab"
install -d -m0755 /mnt/ws
grep -q '^workspace[[:space:]]' /etc/fstab ||
  printf 'workspace\t/mnt/ws\tvirtiofs\tnofail\t0\t0\n' >>/etc/fstab

# `ws` remains as a manual fallback, sourced from the interactive rc files too:
# profile.d is login-shell-only and an i3 terminal is not a login shell.
install -d -m0755 /etc/profile.d
cat >/etc/profile.d/lab-workspace.sh <<'EOF'
# `ws` — mount the lab virtiofs workspace share at /mnt/ws
ws() { sudo mkdir -p /mnt/ws && sudo mount -t virtiofs workspace /mnt/ws && cd /mnt/ws || return; }
EOF
for rc in /etc/zsh/zshrc /etc/bash.bashrc; do
  [ -f "$rc" ] || continue
  grep -q lab-workspace.sh "$rc" ||
    printf '\n. /etc/profile.d/lab-workspace.sh\n' >>"$rc"
done

log "provisioning complete — powering off to seal the golden image"
printf 'provisioned %s vm-bootstrap=%s scrt=%s\n' \
  "$(date -Is)" "$VM_BOOTSTRAP_REF" "$SCRT_REF" >"$MARKER"
rm -f /etc/lab-provision.env
sync
systemctl poweroff
