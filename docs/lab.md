# Lab VMs — security-research virtualization on thoth

Ephemeral libvirt/KVM VMs for security research

- **Host plumbing** — `modules/nixos/lab.nix` (libvirt + swtpm + virtiofsd, two
  lab networks, a storage pool, and the `lab` CLI).
- **Guests** — a Kali golden image (daily driver) and a reproducible NixOS
  attacker VM (`nix build .#lab-attacker`); a Windows client VM for payload dev.
- **Model** — one maintained *golden* image per guest; every `lab up` spins a
  throwaway qcow2 **overlay** on a **transient** domain, so a reboot or
  `lab down` leaves the golden image intact. Only `~/labs/<name>` persists.

## Networks

Defined and autostarted by `libvirt-lab-networks.service` from
`lab/networks/*.xml`:

- **`lab-nat`** (`10.66.1.0/24`) — NAT to the host uplink. The attacker box's
  internet / VPN path.
- **`lab-isolated`** (`10.66.0.0/24`) — no forwarding. Guests talk to each other
  and to lab targets only, never the host LAN or internet. AD/target subnet.

`lab up --net both` gives the attacker a leg on each.

## First-time setup

After the rebuild that enables `modules/nixos/lab.nix`:

```bash
lab build virtio-iso      # Windows guest drivers (from the nixpkgs virtio-win)
lab build kali            # fetch + SHA256-verify + import the Kali qemu image
lab provision kali        # bake i3 + the SCRT toolkit into the golden image
```

`lab build kali` installs the stock golden image to `/var/lib/lab/images/kali.qcow2`.
`lab provision kali` then **bakes it once**: it injects a first-boot script
(`lab/provision/kali-firstboot.sh`) with `virt-customize`, boots the image
headless on `lab-nat`, and that first boot layers on

- the **i3 desktop + dotfiles** from [vm-bootstrap](https://github.com/alexrf45/vm-bootstrap)
  (`debian/install.sh`), and
- the **SCRT security toolkit** from [SCRT](https://github.com/alexrf45/SCRT)
  (`sources/0-base.sh`, `1-tools.sh`, `2-tools.sh`),

then powers the VM off — leaving that the clean, fully-loaded base. Kali is a
rolling release, so the first boot `full-upgrade`s the stock image before
installing anything: a bare `apt-get install` refuses to pull the newer deps
those packages need. Both repos are pinned by ref in the `lab` CLI
(`VM_BOOTSTRAP_REF`, `SCRT_REF`); override either via env for a one-off, and
bump `SCRT_REF` after a SCRT release.

The guest powers off whether it succeeded or not, so `lab provision` judges the
run by a marker baked into the image rather than by the poweroff. On failure it
says so and points at `/var/log/lab-provision.failed` (read it with `virt-cat -a
/var/lib/lab/images/kali.qcow2 …`); for a live post-mortem, `lab up` a throwaway
overlay and poke at it there.

Provisioning is slow (apt + GitHub release binaries + metasploit); watch it with
`sudo tail -f /var/lib/lab/images/provision-kali.log` — libvirt keeps the live
serial log root-only. Re-run `lab build kali && lab provision kali` any time to
refresh the base from the latest scripts.

> The stock Kali image ships `kali:kali` with sudo; provisioning keeps that
> account (passwordless sudo, SCRT's model) and pins i3 as its session. `passwd`
> in-guest if you want a different password.

## Daily use

```bash
# Spin a throwaway Kali box with a persistent workspace, on both networks:
lab up htb --image kali --net both --workspace --ram 8G --cpus 4

lab ls                    # running lab VMs + golden images
lab down htb              # destroy the VM, delete its overlay (golden untouched)
lab clean                 # prune overlays whose domain is gone
```

The console opens fullscreen in `virt-viewer` (`--full-screen --auto-resize=always`),
so spice-vdagent sets the guest resolution to match the client — leave the guest's own
display settings alone. `Ctrl+Alt+F` toggles fullscreen; `Ctrl+Alt+G` releases the pointer.
`~/labs/<name>` is shared into the guest as the virtiofs tag `workspace` and mounts
itself at `/mnt/ws` on boot (an `/etc/fstab` entry baked in by `lab provision`). The
workspace is named after `lab up <name>`, **not** the image — `lab up htb --image kali`
shares `~/labs/htb`.

### Tooling inside the VM

The provisioned Kali image carries the full **SCRT** toolkit baked in (recon,
web, AD, pivoting, priv-esc, OSINT — see the SCRT `sources/` scripts), plus i3
and the dotfiles. Nothing security-related lives on the host; it is all in the
throwaway guest. Need something SCRT doesn't bake? Install it in the running
VM (`sudo apt install …`, `pipx`, a release binary) — it lives on the ephemeral
overlay and vanishes on `lab down`, so the golden image stays clean.

### VPN for lab / engagement traffic

VPN runs **inside the guest** (OpenVPN is installed by the bootstrap). The
`.ovpn` is delivered through the shared workspace so no credential or 1Password
binary ever enters the VM — the host, where 1Password is already unlocked,
fetches it:

```bash
lab up htb --image kali --net nat --workspace
lab vpn htb htb_vpn                 # host: op document get htb_vpn -> ~/labs/htb/vpn/htb_vpn.ovpn
# then inside the guest (/mnt/ws is already mounted):
sudo openvpn --config /mnt/ws/vpn/htb_vpn.ovpn
```

Either order works — the passthrough is live, so a config fetched after the VM is up
shows up in `/mnt/ws` immediately. `lab vpn` defaults to the `Security` vault
(`--vault` to change). `ws` re-mounts the share by hand if you ever unmount it; it is
baked in at `/etc/profile.d/lab-workspace.sh` and sourced from the interactive rc files
as well, since an i3 terminal is not a login shell.

## The NixOS attacker VM

A reproducible alternative to Kali, sharing thoth's exact i3 desktop and shell
(same Home Manager modules — `home-manager/lab-attacker/`), so there is one
config to maintain, not two.

```bash
nix build .#lab-attacker                       # -> ./result (a qcow2)
install -m660 result/nixos.qcow2 /var/lib/lab/images/nixos.qcow2
qemu-img resize /var/lib/lab/images/nixos.qcow2 40G   # qcow is sparse
lab up research --image nixos --net both --workspace
```

Login is `fr3d` with the throwaway-lab password set in
`lab/nixos-attacker/configuration.nix` (a committed yescrypt hash, not
plaintext — rotate it there or `passwd` in the guest), then i3 starts. It
carries direnv + nix-direnv so the nix-ctf `.envrc` shells activate on `cd`.

## The Windows client VM

For payload dev and tasks that need a real Windows box. UEFI + TPM 2.0 are
auto-selected for any `win*` image.

```bash
lab build windows            # quickget Windows 11 media + the virtio-win ISO
qemu-img create -f qcow2 /var/lib/lab/images/win11.qcow2 64G
lab up winsetup --image win11 --net nat \
  --iso /var/lib/lab/iso/windows/*.iso --iso2 /var/lib/lab/iso/virtio-win.iso
```

At *Load driver*, point Setup at the virtio-win CD (`vioscsi`, then `NetKVM`).
After install, run the virtio-win installer + `spice-vdagent` inside Windows,
shut down — `win11.qcow2` is now the golden image. See
`lab/windows/README.md` for the `autounattend.xml` fast path.

Then every run is ephemeral off that golden image:

```bash
lab up payload --image win11 --net isolated --workspace
```

## Storage & paths

| Path | What | Perms |
|---|---|---|
| `/var/lib/lab/images` | golden images + `run-*.qcow2` overlays | `root:libvirtd` 2770 |
| `/var/lib/lab/iso` | installer / driver ISOs | `root:libvirtd` 2770 |
| `~/labs/<name>` | per-engagement workspace (virtiofs) | your user |

Overrides: `LAB_IMAGES`, `LAB_ISO`, `LAB_WORKSPACES`, `KALI_VERSION`.

## Troubleshooting

- **`lab up` can't write the overlay** — confirm you're in the `libvirtd` group
  (`id`); the module adds it, but it takes a fresh login after the first switch.
- **No console / black SPICE window** — the guest agent isn't up yet; wait, or
  `virt-viewer --attach --full-screen lab-<name>`.
- **Desktop frozen after an in-guest resolution change** — the input grab is stuck, not
  the VM. `xfce4-screensaver` wedges on the RandR event and never drops the keyboard /
  pointer grab. Recover without a reboot via the guest agent:
  `virsh qemu-agent-command lab-<name> '{"execute":"guest-exec","arguments":{"path":"/bin/sh","arg":["-c","pkill xfce4-screensaver"]}}'`.
  Resize from the viewer (fullscreen / auto-resize), not from inside the guest.
- **`/mnt/ws` empty, or `ws: command not found`** — a golden baked before the
  fstab entry (goldens from 2026-12-12 or earlier). Mount it by hand with
  `sudo mount -t virtiofs workspace /mnt/ws`, or re-run `lab provision kali`.
  Check the share reached the domain first: `virsh dumpxml lab-<name> | grep -A3 filesystem`.
- **Kali checksum mismatch** — a new weekly image rotated in; bump
  `KALI_VERSION` (`lab ls` shows what's installed) and rerun `lab build kali`.
- **Windows won't see the disk at Setup** — you skipped *Load driver* →
  virtio-win `vioscsi`. Or build the disk with a SATA bus instead.
