{
  inputs,
  outputs,
  pkgs,
  pkgs-unstable,
  config,
  lib,
  ...
}: {
  imports = [
    # SOPS home-manager module (for user-level secrets if needed)
    inputs.sops-nix.homeManagerModules.sops

    # Shared Home Manager modules
    ../../../modules/home-manager/bash.nix
    ../../../modules/home-manager/starship.nix
    ../../../modules/home-manager/terminal.nix
    ../../../modules/home-manager/editor.nix
    ../../../modules/home-manager/tmux.nix
    ../../../modules/home-manager/git.nix
    ../../../modules/home-manager/desktop-i3.nix # i3 (X11) — shared with horus
    ../../../modules/home-manager/desktop.nix # Sway + Dux (Wayland), alongside i3
    ../../../modules/home-manager/dev-tools
    ../../../modules/home-manager/packages.nix
    ../../../modules/home-manager/rss.nix # sfeed reader + the 16-feed reading list
    ../../../modules/home-manager/ssh.nix
    ../../../modules/home-manager/spotify-player.nix # thoth-only: needs the sops client-ID secret
  ];

  home = {
    username = "fr3d";
    homeDirectory = "/home/fr3d";
    stateVersion = "24.11"; # Set once — never change
  };

  # i3 per-host knobs (shared modules/home-manager/desktop-i3.nix).
  local.i3 = {
    wirelessInterface = "wlp1s0";
    primaryOutput = "HDMI-1"; # external-only when plugged in, laptop panel otherwise
  };

  # Reload systemd user services on Home Manager activation
  systemd.user.startServices = "sd-switch";

  programs.home-manager.enable = true;

  # XDG base directory spec
  xdg = {
    enable = true;
    userDirs = {
      enable = true;
      createDirectories = false;
      setSessionVariables = false;
      desktop = "/dev/null";
      documents = "/dev/null";
      download = "${config.home.homeDirectory}/.downloads";
      music = "/dev/null";
      pictures = "/dev/null";
      publicShare = "/dev/null";
      templates = "/dev/null";
      videos = "/dev/null";
    };
  };

  # Font discovery for user-installed fonts
  fonts.fontconfig.enable = true;

  # -----------------------------------------------------------------------
  # thoth-specific GUI apps (daily-driver desktop software from Debian).
  # CLI tools and the browsers live in the shared packages.nix module.
  # -----------------------------------------------------------------------
  home.packages = with pkgs; [
    discord
    slack
    zoom-us # video conferencing (virtual hearings, meetings)
    vlc
    obs-studio
    remmina # RDP/VNC client
    gimp
    teams-for-linux
    calibre # Ebook library + Kindle sync (USB plumbing: modules/nixos/kindle.nix)
  ];

  # -----------------------------------------------------------------------
  # thoth-specific shell aliases
  # -----------------------------------------------------------------------
  programs.bash.shellAliases = {
    # Edit SOPS secrets on thoth. Derives the age private key from the SSH
    # host key on the fly so it never touches disk in plaintext.
    # Usage: sops-thoth secrets/thoth.yaml
    sops-thoth = "SOPS_AGE_KEY=$(sudo cat /etc/ssh/ssh_host_ed25519_key | ${pkgs.ssh-to-age}/bin/ssh-to-age -private-key) sops";
  };

  # -----------------------------------------------------------------------
  # SOPS user-level secrets (optional — extend as needed)
  # -----------------------------------------------------------------------
  # sops = {
  #   defaultSopsFile = ../../../secrets/thoth.yaml;
  #   age.keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
  # };
}
