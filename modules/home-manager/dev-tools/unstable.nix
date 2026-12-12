{ pkgs, pkgs-unstable, ... }:
{
  home.packages = [
    pkgs-unstable.claude-code
  ];

  # direnv — auto-activates .envrc on cd; nix-direnv adds `use flake` support.
  programs.direnv = {
    enable = true;
    enableBashIntegration = true;
    nix-direnv.enable = true;
  };
}
