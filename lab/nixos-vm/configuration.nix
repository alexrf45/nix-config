{
  inputs,
  outputs,
  pkgs,
  pkgs-unstable,
  lib,
  ...
}: {
  # -------------------------------------------------------------------------
  # NixOS attacker VM — the reproducible/shareable variant alongside Kali.
  #
  # Built to a qcow2 via nixos-generators (`nix build .#lab-attacker`), then
  # promoted to a golden image for the `lab` CLI. It is a libvirt/SPICE guest:
  # qemu-guest-agent + spice-vdagent for clipboard/resize, virtiofs for the
  # --workspace mount. The i3 desktop and shell come from the SAME shared HM
  # modules as thoth (home-manager/lab-attacker), so there's one config to
  # maintain, not two. Deep tool profiles come from the nix-ctf devShells run
  # inside this VM — see docs/lab.md.
  # -------------------------------------------------------------------------
  imports = [
    inputs.home-manager.nixosModules.home-manager
    {
      nixpkgs.overlays = [
        outputs.overlays.additions
        outputs.overlays.modifications
        outputs.overlays.unstable-packages
      ];
      home-manager = {
        useGlobalPkgs = true;
        useUserPackages = true;
        extraSpecialArgs = {inherit inputs outputs pkgs-unstable;};
        users.fr3d = import ../../home-manager/lab-attacker/fr3d;
      };
    }
  ];

  # Minimal boot/root so a plain `nixosConfigurations` eval succeeds; the
  # nixos-generators qcow format overrides both at higher priority on build.
  boot.loader.grub.enable = lib.mkDefault true;
  boot.loader.grub.device = lib.mkDefault "/dev/vda";
  fileSystems."/" = lib.mkDefault {
    device = "/dev/vda1";
    fsType = "ext4";
  };

  nixpkgs.config.allowUnfree = true; # terraform (dev-tools), wireshark, …

  networking.hostName = "lab-attacker";
  networking.networkmanager.enable = false;
  networking.useDHCP = lib.mkDefault true; # virtio NIC from lab-nat / lab-isolated

  # Guest integration for the SPICE console + virtiofs workspace passthrough.
  services.qemuGuest.enable = true;
  services.spice-vdagentd.enable = true;

  # Xorg + i3 with a light greeter (mirrors the vm-bootstrap lightdm + i3 flow).
  services.xserver = {
    enable = true;
    xkb.layout = "us";
    videoDrivers = ["qxl" "modesetting"];
    displayManager.lightdm.enable = true;
    windowManager.i3.enable = true;
  };
  services.displayManager.defaultSession = "none+i3";

  fonts.packages = with pkgs; [
    nerd-fonts.iosevka
    font-awesome
    noto-fonts
  ];

  users.users.fr3d = {
    isNormalUser = true;
    description = "fr3d";
    extraGroups = ["wheel" "networkmanager" "wireshark"];
    # Separate throwaway-lab login (yescrypt hash, not plaintext). Rotate with
    # `mkpasswd -m yescrypt` -> replace below, or `passwd` live in the guest.
    initialHashedPassword = "$y$j9T$Aslet6K6UKeFTwVHD170f1$kJRJiUy6omA0Ks9c7ldlMr3qZNTwkUrMcQAPtQhbau0";
  };
  security.sudo.wheelNeedsPassword = false; # throwaway VM; convenience over ceremony

  programs.wireshark.enable = true;

  # Lean base — the arsenal comes from `nix develop ~/projects/nix-ctf#<profile>`.
  environment.systemPackages = with pkgs; [
    git
    tmux
    nmap
    netcat-gnu
    tcpdump
    dnsutils
    python3
    curl
    wget
    jq
    ripgrep
    openvpn # client lab / HTB VPNs
    proxychains-ng
    direnv # drives the nix-ctf .envrc shells
    nix-direnv
  ];

  programs.direnv.enable = true;

  system.stateVersion = "25.11";
}
