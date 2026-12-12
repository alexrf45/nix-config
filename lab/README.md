# lab/

Guest provisioning for the libvirt/KVM security-research VMs. Host plumbing and
the `lab` CLI live in `modules/nixos/lab.nix`; the full guide is
[`docs/lab.md`](../docs/lab.md).

```
bin/lab                 the CLI (wrapped by modules/nixos/lab.nix)
networks/*.xml          lab-isolated (no NAT) + lab-nat definitions
provision/*-firstboot.sh  first-boot scripts baked in by `lab provision`
kali/                   Kali golden-image notes
windows/                Windows client VM: autounattend + driver notes
nixos-attacker/         the reproducible NixOS attacker VM (nix build .#lab-attacker)
```

Quick start:

```bash
lab build kali && lab provision kali        # golden image + i3 + SCRT toolkit
lab up work --image kali --net nat --workspace
lab vpn work htb_vpn                         # .ovpn from 1Password into the workspace
```
