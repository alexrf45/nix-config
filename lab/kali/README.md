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

## Baking i3 + the SCRT toolkit

After `lab build kali`, run `lab provision kali` to layer the i3 desktop
(vm-bootstrap) and the SCRT security toolkit onto the golden image in one
automated first boot — see `docs/lab.md` ("First-time setup"). The result is
the clean, fully-loaded base every `lab up` overlays.

```bash
lab build kali && lab provision kali
```

Anything SCRT doesn't bake, add in the running VM (`apt`, `pipx`, a release
binary) — it lives on the ephemeral overlay and vanishes on `lab down`.
