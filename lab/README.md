# lab/

Guest provisioning for the libvirt/KVM security-research VMs. Host plumbing and
the `lab` CLI live in `modules/nixos/lab.nix`; the full guide is
[`docs/lab.md`](../docs/lab.md).

```
bin/lab                 the CLI (wrapped by modules/nixos/lab.nix)
networks/*.xml          lab-isolated (no NAT) + lab-nat definitions
kali/                   Kali golden-image notes
windows/                Windows client VM: autounattend + driver notes
nixos-attacker/         the reproducible NixOS attacker VM (nix build .#lab-attacker)
```

Quick start:

```bash
lab build virtio-iso && lab build kali
lab up work --image kali --net both --workspace
```
