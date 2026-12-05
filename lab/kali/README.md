# Kali golden image

`lab build kali` fetches `kali-linux-<ver>-qemu-amd64.7z` from
`cdimage.kali.org`, verifies it against the published `SHA256SUMS`, extracts the
qcow2 and installs it to `/var/lib/lab/images/kali.qcow2`.

- Version is `KALI_VERSION` (default tracks the current release — see the module).
  Kali rotates weekly; if the checksum fails, the version moved — bump it:
  ```bash
  KALI_VERSION=2026.3 lab build kali
  ```
- Rebuild over an existing golden image with `FORCE=1 lab build kali`.

## Making it yours

Boot the base once and set it up — the overlay model means this is the only
state that carries forward:

```bash
lab up setup --image kali --net nat
# inside: apt update && apt full-upgrade; add tools, dotfiles, VPN configs;
# default creds are kali/kali — change them.
# shut down cleanly; kali.qcow2 is now your clean base.
```

Every later `lab up --image kali` is a throwaway overlay on top of it.

## Deep tool profiles

Keep the base lean and pull profiles on demand from the nix-ctf shells inside
the VM:

```bash
nix develop ~/projects/nix-ctf#ad     # web | dfir | osint | hunt | full
```
