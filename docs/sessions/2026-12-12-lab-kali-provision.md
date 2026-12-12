# Session summary — 2026-12-12

**Topic:** Remove the devenv/templates layer; add automated i3 + SCRT provisioning to the Kali lab VM, with in-guest VPN delivery.
**Branches/PRs:**
- `chore/remove-dev-environments` → **PR #75** (nix-config) — open
- `feat/lab-kali-provision` → **PR #76** (nix-config) — open
- `feat/debian-kvm-lab` → **PR #1** (alexrf45/vm-bootstrap) — open
**Outcome:** All three PRs open and verified by build/shellcheck. `lab provision kali` debugged to the point where virt-customize succeeds and the Kali guest boots cleanly; **the full end-to-end bake has not yet completed** — resume by running it (see below).

## What prompted this
1. Remove the "development environments" config (devenv).
2. Automate the old manual flow of "install an OS in a VM, then run my bootstrap scripts inside it" so a research VM is ready fast — integrating the [vm-bootstrap](https://github.com/alexrf45/vm-bootstrap) scripts, keeping the virtiofs workspace, and routing lab traffic through VPN.

Key decisions reached during the session (after several pivots):
- **Base = Kali** (not Debian) — SCRT's install scripts assume kali-rolling, so they run unmodified; avoids a brittle Debian port. Extends the existing `lab build kali` path.
- **Tooling = [SCRT](https://github.com/alexrf45/SCRT) scripts**, fetched pinned at bake time (SCRT stays the single source of truth for the arsenal). i3 desktop comes from vm-bootstrap. nix-config vendors neither.
- **Full SCRT list baked** into the golden image.
- **VPN in-guest** (OpenVPN), config delivered via the shared workspace from host 1Password — no `op`/credential in the VM.
- **Removal scope = devenv + templates only**; keep `dev-tools/` and `mise`.

## What changed

### PR #75 — remove devenv + templates (branch `chore/remove-dev-environments`, commit 03681d0)
- Deleted `templates/python/`, `templates/mkdocs/`, the flake `templates` output, `docs/python-devenv.md`, and the `pydev()` helper in `modules/home-manager/bash.nix`.
- Removed `devenv.cachix.org` substituter+key from `flake.nix` and `modules/nixos/nix-settings.nix`; removed `pkgs-unstable.devenv` from `modules/home-manager/dev-tools/unstable.nix`.
- Refreshed stale `devenv` refs in `CLAUDE.md` (example → `mise`) and `dev-tools/mise.nix`.
- Left the 2026-07 archive + session-summary docs as point-in-time history.

### PR #76 — Kali provisioning (branch `feat/lab-kali-provision`, commits 9a63044, 2181b3c, 23c4f81)
- `lab/bin/lab`: new `cmd_provision` (inject firstboot via `virt-customize` → boot golden headless on `lab-nat` → wait for poweroff) + `emit_provision_xml`; new `cmd_vpn` (host `op document get` → `~/labs/<name>/vpn/<doc>.ovpn`). Pinned refs `VM_BOOTSTRAP_REF` (default `main`), `SCRT_REF=5fafa3f…` (v4.3.0). `build_kali` now `chmod 664` the golden; provision pre-checks writability.
- `lab/provision/kali-firstboot.sh` (new): runs once as root on first boot — sets passwordless sudo for the lab user, clones+runs vm-bootstrap `debian/install.sh` and SCRT `sources/{0-base,1-tools,2-tools}.sh` as the user, pins i3 session via AccountsService, bakes a `ws` virtiofs-mount helper, then `systemctl poweroff`. Tees output to `/dev/ttyS0` for host-visible progress.
- `modules/nixos/lab.nix`: added `guestfs-tools` to the CLI `runtimeInputs`; exported `LAB_PROVISION_DIR` and **`LIBGUESTFS_PATH=${libguestfs-appliance}`**.
- Docs: rewrote `docs/lab.md`, `lab/README.md`, `lab/kali/README.md` for the Kali+i3+SCRT+vpn flow; dropped retired `nix-ctf` references (the nixos-attacker section still references nix-ctf — left as a separate guest, out of scope).

### vm-bootstrap PR #1 (branch `feat/debian-kvm-lab`, commit ef6f455) — `debian/install.sh`
- Dropped `open-vm-tools` → `qemu-guest-agent` + `spice-vdagent` (KVM).
- Made fully non-interactive (`apt-get -y`, `rustup -y`, `unzip -o`, `fc-cache -f`); wrapped the loose font download in a function.
- Dropped the 1Password CLI and lazygit (research box).
- Enabled the `alexrf45/dotfiles` `.cfg` checkout (was commented out); `TARGET_USER` now derived from the invoking user (works as `kali`).
- Enable lightdm without starting it (headless provisioning); removed dead `kube_install`; codename-aware HashiCorp apt line; fixed greeter bg path (`skull.jpg` → `/usr/share/pixmaps/nice.jpg`).

## Verification
- `nix flake check` — all pass (`templates` output gone; `thoth` + `lab-attacker` evaluate).
- `nixos-rebuild build --flake .#thoth` — builds clean on every iteration (also gates `lab/bin/lab` through shellcheck via `writeShellApplication`).
- `shellcheck -S warning` + `bash -n` clean on `lab/bin/lab`, `lab/provision/kali-firstboot.sh`, and vm-bootstrap `debian/install.sh`.
- `libguestfs-test-tool` with `LIBGUESTFS_PATH` set → `===== TEST FINISHED OK =====` (confirmed the appliance fix).
- Transient diag boot of `kali.qcow2` with a qxl device → screenshot showed the Kali lightdm login (image boots fine; confirmed the missing-video-device diagnosis).

## Gotchas noted
- **NixOS libguestfs needs `LIBGUESTFS_PATH`** pointing at `pkgs.libguestfs-appliance`, else `virt-customize` fails with `guestfs_launch failed`. Wired into the `lab` wrapper.
- **Provisioning VM must have a video device** (qxl). Without one the Kali guest busy-loops in early boot (~90 MB RSS, high CPU) and never reaches the firstboot. Now included + a localhost VNC graphics device.
- **Serial log is empty unless the firstboot tees to `/dev/ttyS0`** — Kali's console is graphical. Fixed.
- The lab domain lives in **`qemu:///system`**; a bare `virsh list --all` (session URI) shows nothing. Use `sudo virsh …` or `LIBVIRT_DEFAULT_URI=qemu:///system`.
- The golden `kali.qcow2` was `root:root 644` (unwritable); fixed once with `sudo chown root:libvirtd … && chmod 664`. New builds are 664.
- My Bash sandbox leaks `LD_LIBRARY_PATH`, causing a false `GLIBC_2.43` error when it launches qemu directly — prefix `env -u LD_LIBRARY_PATH`. libvirt-launched VMs are unaffected.
- Re-running `lab provision` injects a duplicate firstboot, but it's harmless — the first powers off before a second could run.

## Follow-ups / open items
1. **Finish the end-to-end bake** (not yet done):
   ```bash
   sudo nixos-rebuild switch --flake .#thoth
   VM_BOOTSTRAP_REF=feat/debian-kvm-lab lab provision kali
   tail -f /var/lib/lab/images/provision-kali.log
   # done when the domain leaves: sudo virsh list --all
   ```
   Then smoke-test: `lab up htb --image kali --net nat --workspace`, confirm i3 + SCRT tools, and `lab vpn htb htb_vpn`.
2. **Merge order:** land vm-bootstrap PR #1 to its `main` first, then drop the `VM_BOOTSTRAP_REF=…` prefix (PR #76 defaults to `main`). Consider pinning `VM_BOOTSTRAP_REF` to a SHA after merge for reproducibility.
3. Review/merge PR #75 and #76.
4. If the real bake reveals timing issues, the `max=7200` wait cap and poweroff detection in `cmd_provision` may need tuning.
5. Possible later: pin `KALI_VERSION` freshness; decide the nixos-attacker VM's fate vs. this Kali flow (still references `nix-ctf`).
