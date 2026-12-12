# Session summary — 2026-12-12

**Topic:** Take the Kali lab-VM provisioning flow from "builds but never baked
end to end" to a fully working, repeatable golden image: i3 + SCRT toolkit, SCRT
shell, a tuned VM desktop, and a preconfigured Firefox — then verify a real VM
(VPN, FoxyProxy, bookmarks) live.

**Repos / branches:**
- `nix-config` `feat/lab-kali-provision` → **PR #76** (open)
- `nix-config` `chore/remove-dev-environments` → **PR #75** (open, untouched this session)
- `vm-bootstrap` `feat/debian-kvm-lab` → **PR #1** (open)

**Outcome:** The golden bakes cleanly and is verified. In a live guest the user
confirmed: VPN up (starship `VPN:` indicator), FoxyProxy auto-installed with the
three lab proxies, the pentest bookmarks bar, 1920×1080, a snappy desktop. Bake
#7 rolled every change below into the sealed image. Both branches are
merge-ready; nothing is left half-applied.

## How it went

The previous session left `lab provision kali` injecting + booting but never
completing a full bake. Tonight's first real bake failed four times, each a
third-party installer assuming a Debian/Ubuntu **codename** on `kali-rolling`,
plus a base-image staleness problem — all fixed — after which the scope grew
into shell/desktop/browser polish the user asked for.

### Getting the bake to complete (vm-bootstrap `debian/install.sh`)

- **`paprefs`** depends on `pulseaudio-module-gsettings`, which conflicts with
  `pipewire-pulse` (a hard dep of `kali-desktop-xfce`) — unsatisfiable, aborted
  the whole `apt install`. Dropped. (`bfe6933`)
- **Base staleness:** the stock image lagged kali-rolling by ~1500 packages and a
  bare `apt install` refuses the newer deps those packages need. The firstboot
  now `full-upgrade`s first (noninteractive, `--force-confold/-confdef`).
- **terraform** added the HashiCorp apt repo keyed on the codename → `kali-rolling`
  404 (upstream only ships trixie/bookworm/noble). Dropped terraform. (`a724694`)
- **docker** via `get.docker.com` had the same codename 404; switched to Kali's
  `docker.io` + `docker-compose`. (`62ef6b6`)
- **Re-bakeability:** SCRT's clones and the dotfiles clone weren't idempotent;
  guarded them so a re-bake over a half-provisioned golden doesn't abort.

### Honest reporting (nix-config `lab/provision/kali-firstboot.sh`, `lab/bin/lab`)

A failed install left the firstboot dead *before* `systemctl poweroff`, so the
host either waited to the 7200 s cap or — if the domain was destroyed by hand —
printed "provisioned" over an empty image. Now: `set -Eeuo pipefail` + an `ERR`
trap that records the failing line to `/var/log/lab-provision.failed` and powers
off either way; success writes `/var/log/lab-provision.ok` with the pinned refs;
`cmd_provision` `virt-cat`s that marker and judges the run by it, not by the
poweroff. Also fixed a stale-log `EPERM` that blocked the run before boot, and
the progress hint (libvirt keeps the serial log root-only → `sudo tail -f`).
(`3c822c1`)

### Shell: folded onto SCRT (vm-bootstrap `0d0285d`, nix-config `b205f3b`)

The bare-repo checkout of the frozen `alexrf45/dotfiles` was wrong for a lab
guest: it sourced `/home/fr3d/...` paths, called oh-my-zsh/zoxide/brew unguarded
(the four errors the user saw), built `PATH` with empty fields (`.` on PATH — a
real foothold on a box you `cd` into loot on), and checked out `.ssh/config`, git
identity and 1Password `agent.toml` into every VM. Replaced: the shell layer now
comes from **SCRT** (`resources/zsh` + `starship.toml` + `tmux.conf`) via
`SCRT_DIR`, which the firstboot passes from the checkout it already makes. The
firstboot clones both repos up front. The desktop layer is vendored under
`vm-bootstrap/debian/dotfiles/`. A legacy-`~/.cfg` purge (`69b0a29`) and an
unconditional `~/.zsh` rebuild clear what older images left behind, including
leaked zsh layers (`aws/kube/tf/history/...`).

### Desktop polish

- **nvim**: `neovim_config_install` ran *after* the dotfiles, clobbering the
  user's config with LazyVim starter (colors + 14 plugins lost, `nvim.bak.*`
  piling up one per bake). Reordered + guarded; the dotfiles overlay now wins.
- **kitty** added (i3's `$mod+Return` and workspace-1 autostart target it;
  it was never installed).
- **i3blocks**: Kali ships no `i3blocks-contrib`, so `/usr/share/i3blocks/*`
  didn't exist and every block but the clock failed on loop. The four needed
  (`cpu_usage iface memory volume-pulseaudio`) are installed from the contrib
  repo at a pinned ref; battery/temperature dropped (meaningless under QEMU).
- **Audio**: the lab VM had a spice backend but no `<sound>` device → no sinks.
  Added `<sound model='ich9'/>` to the `lab up` XML.
- **pactl / playerctl** added (dead XF86Audio keybindings, mediaplayer block).
- **Fonts**: added UbuntuMono Nerd Font (the i3 bar font, previously missing and
  silently falling back); fonts now skip if already present.
- **picom** (`5ac5626` then `4207cce`): on QXL (no GL accel) it ran ~20 % CPU and
  made apps lag and rofi flicker. First retuned (xrender + no blur + damage),
  then removed entirely at the user's call — it ships an XDG autostart that runs
  independent of i3, so `install.sh` *purges* it rather than just omitting it.
- **xrandr** (`8c16cbc`): config targeted `HDMI-1`/`eDP-1` (the laptop's
  outputs); QXL exposes a single `Virtual-1`, so it no-op'd at 1024×768. Repointed
  to `Virtual-1 --mode 1920x1080`.

### yarn + recon scripts (vm-bootstrap `31a5993`, `8c16cbc`)

- `markdown-preview.nvim` builds with `cd app && yarn install`; the guest had no
  node at all. Added `nodejs`/`npm`/`yarnpkg` (Kali packages) + a `yarn`→`yarnpkg`
  symlink. Verified the plugin's `yarn install` runs clean (yarn 4.1).
- Vendored `dorks`, `https-server`, `pub-ip` into `~/.local/bin` (on PATH via
  SCRT's `.zprofile`), fixing two defects while at it (`https.py`'s
  `except A | B` → tuple; `https-server`'s undefined-var `shred` under `set -u`).

### Firefox (vm-bootstrap `8dcb521`)

Baked via Kali's own Firefox enterprise policy (deep-merged into the distro
`policies.json`, idempotent via a pristine `.vmb-orig`):
- **FoxyProxy Standard** force-installed; its three proxies (Burp http :8080,
  SOCKS socks5 :1080, Tor socks5 :9050 with `proxyDNS`) fed through the
  `3rdparty` managed-storage key. The v9 proxy schema and the "managed `data`
  must be a non-empty array or it's silently ignored" contract were pinned from
  the FoxyProxy source, not guessed.
- **Bookmarks** toolbar seeded (HackTheBox, GTFOBins, LOLBAS, revshells,
  CyberChef, PayloadsAllTheThings, HackTricks); Kali already sets
  `NoDefaultBookmarks`, so these are the whole bar.

### Host-side durability (nix-config `b205f3b`)

`dynamic_ownership = 0` in libvirt `qemu.conf`: libvirt was chowning the golden
to root on VM start and leaving it `root:root` (unwritable) after, failing the
next `lab provision` pre-check. qemu runs as root here anyway, so the chowning
bought nothing. (Generated file lives at `/var/lib/libvirt/qemu.conf` on NixOS,
not `/etc`; needs a `systemctl restart libvirtd` to take effect.)

## Verification

- 7 bakes; the last (bake #7) folded in every change above, judged by the
  `/var/log/lab-provision.ok` marker.
- `nix flake check` and `nixos-rebuild build --flake .#thoth` clean after each
  nix-config change; `shellcheck -S warning` clean on every bootstrap script.
- Sealed-image spot checks via `virt-cat`/`virt-ls`: SCRT shell + starship,
  oh-my-zsh plugin symlinks, exactly the 5 intended `~/.zsh` layers, nvim colors
  surviving, identity files purged, i3blocks scripts, recon scripts executable,
  FoxyProxy proxies + bookmarks in the policy.
- **Live, user-confirmed:** VPN connected (starship indicator), FoxyProxy with
  the three proxies, bookmarks bar, 1920×1080, snappy desktop.

## Follow-ups

1. **Merge order:** land vm-bootstrap PR #1 to its `main`, then drop the
   `VM_BOOTSTRAP_REF=feat/debian-kvm-lab` override from the bake command — and
   pin `VM_BOOTSTRAP_REF` to the merge SHA in `lab`, so a bake can't silently
   follow a moving branch. Consider the same for `SCRT_REF` cadence.
2. Review/merge nix-config PR #76 and PR #75.
3. The nixos-attacker VM still references the retired `nix-ctf` — out of scope,
   decide its fate separately.
4. Live launch later: `lab up <engagement> --image kali --net nat --workspace`,
   then `lab vpn <engagement> <op-doc>` (1Password unlocked + CLI integration on).
