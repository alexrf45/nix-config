{ inputs, outputs, pkgs-unstable, ... }:
{
  imports = [
    ./hardware-configuration.nix
    ./storage.nix
    ./luks-data-drive.nix

    # NixOS system modules
    ../../modules/nixos/nix-settings.nix
    ../../modules/nixos/hardware-intel.nix   # Intel Iris Xe (thoth-specific)
    ../../modules/nixos/networking.nix
    ../../modules/nixos/security.nix
    ../../modules/nixos/desktop-x11.nix      # Xorg + i3 (thoth-specific)
    ../../modules/nixos/desktop.nix          # Sway session alongside i3 (pick at GDM)
    ../../modules/nixos/dux.nix              # Dux Shell (Sway session only)
    ../../modules/nixos/audio.nix
    ../../modules/nixos/virtualisation.nix
    ../../modules/nixos/smartcard.nix
    ../../modules/nixos/avd4linux.nix        # Azure Virtual Desktop + CAC (needs smartcard.nix)
    #../../modules/nixos/imobile.nix          # iOS-over-USB (iPhone backup / iMessage export)
    ../../modules/nixos/kindle.nix           # Kindle-over-USB (udisks2 + MTP) for calibre
    ../../modules/nixos/syncthing.nix
    ../../modules/nixos/searxng.nix          # private metasearch for Kindly MCP (thoth-only)
    ../../modules/nixos/spotify-player.nix   # custom Spotify client ID via sops (thoth-only)

    # SOPS-nix system module
    inputs.sops-nix.nixosModules.sops

    # Home Manager as NixOS module
    inputs.home-manager.nixosModules.home-manager
    {
      # CRITICAL: overlays declared here, NOT inside any home.nix
      # With useGlobalPkgs = true, overlays inside home.nix are silently ignored.
      nixpkgs.overlays = [
        outputs.overlays.additions
        outputs.overlays.modifications
        outputs.overlays.unstable-packages
      ];

      home-manager = {
        useGlobalPkgs = true;
        useUserPackages = true;
        extraSpecialArgs = {
          inherit inputs outputs pkgs-unstable;
        };
        users.fr3d = import ../../home-manager/thoth/fr3d;
      };
    }
  ];

  networking.hostName = "thoth";

  # nixpkgs defaults EDITOR to nano; HM's nvim export only reaches login shells.
  environment.variables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
  };

  # Tailscale mesh VPN (mirrors the Debian tailscale setup).
  services.tailscale.enable = true;

  # Tailscale from unstable: stable nixos-26.05 is stuck on the 1.98 series,
  # months behind upstream. This option drives tailscaled *and* the CLI, so it
  # upgrades the whole install. Drop it once stable reaches >= 1.102.
  services.tailscale.package = pkgs-unstable.tailscale;

  # libvirt/KVM + virt-manager (mirrors the Debian QEMU/libvirt setup).
  # Docker is already enabled by modules/nixos/virtualisation.nix.
  virtualisation.libvirtd.enable = true;
  programs.virt-manager.enable = true;
  users.users.fr3d.extraGroups = [ "libvirtd" "kvm" ];

  # Set once during initial install — never change after activation
  system.stateVersion = "25.11";
}
