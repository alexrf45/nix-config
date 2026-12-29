{
  inputs,
  pkgs,
  config,
  ...
}: {
  # Lean attacker-VM home. Reuses the SAME shared HM modules as thoth so the
  # shell, prompt, terminal, editor, tmux, git and especially the i3 desktop
  # are byte-identical to the host — no second config to drift. thoth-only
  # pieces (Sway/Dux, spotify, daily-driver GUI apps) are intentionally dropped.
  imports = [
    ../../../modules/home-manager/bash.nix
    ../../../modules/home-manager/starship.nix
    ../../../modules/home-manager/terminal.nix
    ../../../modules/home-manager/editor.nix
    ../../../modules/home-manager/tmux.nix
    ../../../modules/home-manager/git.nix
    ../../../modules/home-manager/desktop-i3.nix # the i3 desktop, shared with thoth
    ../../../modules/home-manager/dev-tools
    ../../../modules/home-manager/ssh.nix
  ];

  home = {
    username = "fr3d";
    homeDirectory = "/home/fr3d";
    stateVersion = "24.11";
  };

  # Single virtual head; no external-display auto-switch, no real wifi.
  local.i3 = {
    primaryOutput = null;
    internalOutput = "Virtual-1";
    wirelessInterface = "enp1s0";
  };

  systemd.user.startServices = "sd-switch";
  programs.home-manager.enable = true;
  fonts.fontconfig.enable = true;

  xdg.enable = true;

  # GUI research tools that belong in the isolated VM, not on the host.
  # The deep tool profiles come from `nix develop ~/projects/nix-ctf#<profile>`
  # inside this VM (see docs/lab.md) rather than being baked in here.
  home.packages = with pkgs; [
    firefox # Burp proxy target / web recon
    remmina # RDP/VNC to Windows targets
    wireshark
  ];
}
