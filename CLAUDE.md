# NixOS Config

NixOS flake for personal laptops — `thoth` is the only active host; `horus` is retired (2026-09).
Stable `nixos-26.05` + a `nixos-unstable` overlay for select packages;
Home Manager as an integrated module (`useGlobalPkgs`); secrets via SOPS + age.

## Hosts

| Host    | Machine                | GPU                            | Desktop                          | Role                           | Status  |
|---------|------------------------|--------------------------------|----------------------------------|--------------------------------|---------|
| `thoth` | Intel i5-1155G7        | Intel Iris Xe                  | Sway + Dux (Wayland); i3 fallback | writing / research / dev daily driver | active  |
| `horus` | Acer Nitro 5           | AMD iGPU + NVIDIA (PRIME)      | i3 (X11)                         | former workstation             | retired |

Build/switch: `sudo nixos-rebuild switch --flake .#thoth` (see the `/rebuild` command).

> **horus is retired (2026-09).** Its `nixosConfigurations.horus` flake output was removed, but
> its config (`hosts/horus/`, `home-manager/horus/`, and horus-only modules like `hardware.nix`
> and `ollama.nix`) is kept in the repo, unmaintained. To revive it, re-add the output in
> `flake.nix` (a copy of the `thoth` block pointing at `./hosts/horus`), expect to fix eval
> drift, and set the real PRIME bus IDs first (`docs/bootstrap.md`).

Hardware/storage/boot detail lives in `docs/hardware.md`; first-time setup in `docs/bootstrap.md`;
the two desktop sessions (GDM pinning, Dux, X11/Wayland split) in `docs/desktop.md`.
Local inference on a planned second host (`ptah`, a Strix Halo box on the tailnet) is evaluated in
`docs/local-inference-plan.md` — planning only, nothing bought or built.

## Structure

```
hosts/<host>/          host entry + hardware-configuration.nix
modules/nixos/         system modules (hardware, networking, security, desktop, audio, …)
modules/home-manager/  HM modules (shell, terminal, editor, tmux, git, dev-tools, …)
home-manager/<host>/   per-user HM entry point
overlays/              unstable-packages + additions (vendored pkgs) + unstable-pins overlays
pkgs/                  vendored derivations (1Password CLI/GUI beta) + pinned manifests
templates/             flake templates (python, mkdocs)
secrets/               SOPS-encrypted .yaml (age)
```

Shared modules split into host variants where hardware differs — e.g. `hardware.nix` vs
`hardware-intel.nix`. thoth has **consolidated on Wayland**: Sway + Dux Shell
(`modules/nixos/desktop.nix` + `dux.nix`, HM `desktop.nix`) is the default session, pinned via
`defaultSession = "sway"`. i3 (X11) (`desktop-x11.nix` + HM `desktop-i3.nix`) is the fallback,
pickable at the GDM gear icon. `desktop-x11.nix` also carries what both sessions need (GDM, fonts,
xkb, portals), so it stays imported — see `docs/desktop.md`.

## Key design decisions

- nixpkgs `nixos-26.05` stable + `nixos-unstable` overlay for select packages.
- **Where a package's version comes from**, in order of preference — promote reluctantly, demote
  eagerly, and note (in one line) what retires each override:
  1. stable `nixpkgs` — the default.
  2. `pkgs-unstable.<pkg>` — stable is too old, the channel's cadence is fine (`mise`,
     `tailscale`). Moves on `/flake-update`.
  3. a pin on top of unstable (`overlays/unstable-pins.nix`) — the package moves faster than the
     channel. `claude-code` lives here: it ships ~daily, and bumping the whole unstable input to
     chase it also rebuilds `spotify-player` from source. Bumping a pin is independent of the lock.
  4. vendored `pkgs/*.nix` + `overlays/additions.nix` — not in nixpkgs at all (1Password betas,
     `imessage-exporter`, `proton-drive-cli`).
  5. an upstream flake input — upstream publishes a good flake and you want to track it
     (`spotify-player`).
- Home Manager integrated (`useGlobalPkgs = true`); overlays declared in `hosts/<host>/default.nix`, not in home.nix.
- horus GPU (retired host): NVIDIA PRIME offload (AMD drives the display, NVIDIA on demand).
- Sound: PipeWire + WirePlumber; Display: Sway + Dux Shell (Wayland) is the default session, i3 (X11) the fallback — `docs/desktop.md`.
- Secrets: SOPS + age (key at `~/.config/sops/age/keys.txt`, never in the repo → `/run/secrets/` after activation).
- Security-research VMs: ephemeral libvirt/KVM guests (Kali + a NixOS attacker VM + Windows) via `modules/nixos/lab.nix` and the `lab` CLI — `docs/lab.md`.

> **Note:** the security-research tooling (CTF/pentest devShells, `secBundles`, the `scrt`
> engagement scaffolder, vendored offensive tools) was retired in 2026-07 — day-to-day is now
> writing / research / dev. See `docs/security-tooling-archived.md` to revive it.

## Working in this repo

- **Git:** feature branch off `main`, PR into `main` — never commit to `main` directly (`.claude/rules/common/git-workflow.md`).
- **Verify by building:** `nix flake check` and `nixos-rebuild build --flake .#<host>` (`thoth`, the only host) before landing a flake update (`.claude/rules/common/testing.md`, `/flake-update`).
- **Format** Nix with `alejandra` (`nix fmt`).

Reference: <https://github.com/alexrf45/h0me>, <https://github.com/alexrf45/dotfiles> (mirrored in `dotfiles/`).
