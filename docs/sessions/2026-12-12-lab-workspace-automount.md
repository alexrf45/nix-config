# Session summary — 2026-12-12

**Topic:** A `.ovpn` delivered by `lab vpn` was invisible inside a running Kali
guest — diagnose why, make the virtiofs workspace mount itself, and verify it on
the existing golden image rather than only in the next bake.

**Branches/PRs:** `fix/lab-workspace-automount` → **PR #78** → merged to `main` as
`28d138a` (commit `f6013e9`). Branch deleted.

**Outcome:** Shipped and live. The workspace now mounts at boot via `/etc/fstab`;
the fix is baked into `lab/provision/kali-firstboot.sh` for future goldens **and**
patched into the existing `/var/lib/lab/images/kali.qcow2` with `virt-customize`,
so no re-bake was needed. Confirmed working in the user's own running `lab-kali`.
One improvement was found after the merge and is deferred — see Follow-ups.

## What prompted this

The user spun up a Kali VM, ran `lab vpn`, and the config never appeared in the
guest. Initial suspicion was that the workspace had not been shared.

It had been. The host side was correct throughout: the domain carried the
virtiofs device (`source dir='/home/fr3d/labs/kali'`, `target dir='workspace'`),
`virtiofsd` was serving it, and `~/labs/kali/vpn/htb_vpn.ovpn` was on disk. The
guest simply never mounted it.

**Root cause:** the `ws` helper existed *only* in
`/etc/profile.d/lab-workspace.sh`, and Debian's `/etc/zsh/zprofile` sources
`/etc/profile` for **login shells only**. The lab user's shell is zsh and a
terminal opened from i3 is a non-login interactive shell, so `ws` was undefined
exactly where it gets typed, and `/mnt/ws` never existed:

```
login zsh:                   ws is a shell function from /etc/profile.d/lab-workspace.sh
interactive non-login zsh:   ws not found
interactive non-login bash:  ws not found
```

## What changed

- **`lab/provision/kali-firstboot.sh`** — stop depending on a shell function:
  - bake `workspace /mnt/ws virtiofs nofail 0 0` into `/etc/fstab` and
    pre-create `/mnt/ws`, so the share mounts at boot;
  - `nofail` so a VM started *without* `--workspace` still boots;
  - keep `ws` as a manual fallback, now also sourced from `/etc/zsh/zshrc` and
    `/etc/bash.bashrc`. Both appends are grep-guarded, so re-running
    `lab provision` cannot duplicate them.
- **`docs/lab.md`** — document the automount; drop the stale `ws` step from the
  VPN flow; state that the workspace is named after `lab up <name>` and **not**
  `--image`; add a troubleshooting entry for goldens baked before today.
- **`/var/lib/lab/images/kali.qcow2`** (not in git) — the same block applied in
  place with `virt-customize --run`, after a full 32 GB backup. Backup removed
  once the boot test passed.

## Verification

| Check | Result |
|---|---|
| `nix flake check` | all checks passed |
| `nixos-rebuild build --flake .#thoth` | rc=0 |
| `shellcheck` + `bash -n` on the firstboot script | clean |
| Golden readback (`virt-cat` fstab, `virt-ls /mnt`, both rc files, provision marker) | all four edits present; marker intact ⇒ image not corrupted |
| **Boot test** — fresh headless VM off the patched golden | `workspace on /mnt/ws type virtiofs`, `mnt-ws.mount` active, canary file readable as `kali`, `ws` resolves in non-login zsh |
| Live check of the user's own `lab-kali` | mounted, `htb_vpn.ovpn` visible, system `running` |
| New empty workspace + `lab vpn` simulated mid-session | `vpn/` and the file appeared instantly, no remount; mode-600 file readable as `kali` (host uid 1000 → `kali`) |

Test VMs were booted headless (hand-written XML, no `virt-viewer`) so they would
not take over the user's display. All test domains, overlays and workspaces were
removed afterwards.

## Gotchas noted

- **`profile.d` is login-shell-only.** Anything a user is expected to *type* in
  an i3 terminal must also reach `/etc/zsh/zshrc` / `/etc/bash.bashrc`. This is
  what made the original bug invisible — `ws` tested fine from a login shell.
- **`virt-customize` dies with a bogus `GLIBC_2.43 not found`** (via
  `libasound.so.2`) when run from a Claude Code Bash call: the harness leaks
  `LD_LIBRARY_PATH` into the qemu that libguestfs spawns, so `guestfs_launch`
  fails. Prefix with `env -u LD_LIBRARY_PATH`. Same trap as GUI apps; it hits
  `lab provision` too if run from inside a session rather than the user's shell.
- Running `virt-customize` by hand needs the env `lab.nix` normally supplies:
  `LIBGUESTFS_PATH=<libguestfs-appliance>` plus `guestfs-tools`/`qemu` on `PATH`.
- **Never patch a golden while a VM runs off it** — it is the overlay's backing
  file. Wait for `lab down`.
- **Workspace name follows `lab up <name>`, not `--image`.** `lab vpn htb …`
  with a `lab up kali …` VM writes to a directory nothing has mounted. The user
  hit exactly this: identical configs in both `~/labs/htb/vpn/` and
  `~/labs/kali/vpn/`, only the latter reachable. Now documented in `docs/lab.md`.
- **Ordering does not matter.** virtiofs passthrough is live, so `lab vpn` after
  `lab up` shows up in `/mnt/ws` immediately — no remount, directories included.
- A guest powered off from *inside* leaves the transient domain gone but
  `run-<name>.qcow2` behind, which then blocks the next `lab up` with
  "overlay exists". `lab clean` / `lab down <name>` clears it.
- The guest agent (`virsh qemu-agent-command … guest-exec`) is a good headless
  way to inspect a running lab VM without touching the SPICE console.

## Follow-ups / open items

1. **Switch `nofail` → `noauto,x-systemd.automount`** in
   `lab/provision/kali-firstboot.sh`, then apply the same change to the existing
   golden. **This is the main deferred task.**

   *Why:* `nofail` keeps a VM started without `--workspace` bootable, but it
   lands in `degraded` state with a red failed `mnt-ws.mount` — misleading
   mid-engagement. Measured both ways on the patched golden:

   | `lab up` without `--workspace` | `nofail` (shipped) | `noauto,x-systemd.automount` |
   |---|---|---|
   | Boots | yes | yes |
   | `systemctl is-system-running` | `degraded` | `running` |
   | Failed units | `mnt-ws.mount` | none |
   | Touching `/mnt/ws` | empty dir, silent | `No such device` (accurate) |
   | **With** `--workspace` | mounted at boot | mounts on first access, transparent |

   Both halves were verified in throwaway overlays: with the share,
   `ls /mnt/ws/vpn/` silently triggered the mount and read the config; without
   it, clean boot and no failed units. Only behavioral difference is laziness
   (mounts on first touch, not at boot) — invisible in practice. `autofs` is
   available in the guest (`nodev autofs` in `/proc/filesystems`).

   *How to apply:* edit the fstab line in the firstboot block, then for the live
   golden (requires `lab down` first, VM must not be running):

   ```bash
   env -u LD_LIBRARY_PATH \
     LIBGUESTFS_PATH=<libguestfs-appliance store path> \
     virt-customize -a /var/lib/lab/images/kali.qcow2 --run <patch.sh>
   ```

   where `patch.sh` rewrites the existing line:

   ```sh
   sed -i 's#^workspace\t/mnt/ws\tvirtiofs\tnofail\t0\t0$#workspace\t/mnt/ws\tvirtiofs\tnoauto,x-systemd.automount\t0\t0#' /etc/fstab
   ```

   Back the golden up first (32 GB; ~1.6 TB free) and update the `docs/lab.md`
   automount wording in the same PR.

2. The golden was baked with `VM_BOOTSTRAP_REF=feat/debian-kvm-lab`
   (`virt-cat /var/log/lab-provision.ok`), i.e. before `b2bdd8b` pinned
   `VM_BOOTSTRAP_REF` to the PR #1 merge SHA. Harmless now, but the next bake
   will shift to the pinned SHA — worth knowing if guest behavior changes.
3. Stale `run-kali.qcow2` was left in place during this session at the user's
   discretion; `lab clean` prunes it.
