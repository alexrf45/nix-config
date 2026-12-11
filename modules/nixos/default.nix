# NixOS module index — exported as outputs.nixosModules.* for external consumption.
# Within this repo, modules are imported by path in hosts/horus/default.nix.
{
  hardware        = import ./hardware.nix;          # horus — AMD + NVIDIA
  hardwareIntel   = import ./hardware-intel.nix;    # thoth — Intel Iris Xe
  networking      = import ./networking.nix;
  security        = import ./security.nix;
  desktop         = import ./desktop.nix;           # horus — Sway (Wayland)
  desktopX11      = import ./desktop-x11.nix;       # thoth — i3 (X11)
  audio           = import ./audio.nix;
  virtualisation  = import ./virtualisation.nix;
  lab             = import ./lab.nix;               # libvirt/KVM research VMs + `lab` CLI
  nixSettings     = import ./nix-settings.nix;
  imobile         = import ./imobile.nix;           # iOS-over-USB (libimobiledevice + usbmuxd)
}
