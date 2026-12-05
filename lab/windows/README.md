# Windows client VM

A real Windows guest for payload development and tasks that don't fit Linux.
UEFI (OVMF) + an emulated TPM 2.0 (swtpm) are auto-selected for any `win*`
image, so Windows 11's hardware checks pass.

## Build the media

```bash
lab build windows            # quickget Windows 11 ISO + builds virtio-win.iso
```

Media lands in `/var/lib/lab/iso/windows/` and the driver CD in
`/var/lib/lab/iso/virtio-win.iso`. (Microsoft evaluation media is time-limited
and re-arming is capped — rebuild when it lapses. `WIN_RELEASE=10 lab build
windows` for Windows 10.)

## Install to a golden image

```bash
qemu-img create -f qcow2 /var/lib/lab/images/win11.qcow2 64G
lab up winsetup --image win11 --net nat \
  --iso /var/lib/lab/iso/windows/*.iso \
  --iso2 /var/lib/lab/iso/virtio-win.iso
```

Windows Setup won't see the virtio disk until you feed it the driver:
*Load driver* → the virtio-win CD → `vioscsi\w11\amd64` (storage), then
`NetKVM\w11\amd64` (network). After the desktop comes up, run
`virtio-win-gt-x64.msi` and `spice-vdagent` from the CD, then shut down. That
qcow2 is now the golden image; every later `lab up --image win11` is ephemeral.

## Unattended fast path

`autounattend.xml` here automates Setup (local admin, region, virtio storage
driver, OOBE skip). Put it on a small extra ISO and attach it as a third CD, or
drop it at the root of a FAT-formatted virtual floppy. It creates a local
`lab` / `lab` admin — change the password, this is a lab box. Adjust the
`<DriverPaths>` drive letter to wherever the virtio-win CD mounts (often `E:`).
