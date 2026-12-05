{
  description = "fr3d's NixOS configuration — thoth";

  nixConfig = {
    substituters = [
      "https://cache.nixos.org"
      "https://nix-community.cachix.org"
      "https://devenv.cachix.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
    ];
  };

  inputs = {
    # Primary stable channel
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";

    # Unstable channel — used via overlay for select packages only
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";

    # Home Manager pinned to matching stable release
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # SOPS-nix for secrets management
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # spotify-player — upstream flake, pinned ahead of nixpkgs.
    # Stable ships 0.23.0 and unstable 0.24.1; both predate the v0.25.0 Web API
    # rework (upstream PR #1077) that this config needs. See the override in
    # overlays/modifications.nix for the full rationale.
    # Follows nixpkgs-unstable: the rspotify 0.16 migration needs a newer Rust
    # toolchain than stable carries, and reusing the existing unstable pin
    # avoids dragging in a third nixpkgs evaluation.
    spotify-player = {
      url = "github:aome510/spotify-player/v0.25.1";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
  };

  outputs = { self, nixpkgs, nixpkgs-unstable, home-manager, sops-nix, ... }@inputs:
  let
    system = "x86_64-linux";
    inherit (self) outputs;

    # Unstable channel, plus version pins layered on top of it — see
    # overlays/unstable-pins.nix (claude-code is pinned ahead of the channel).
    pkgs-unstable = import nixpkgs-unstable {
      inherit system;
      config.allowUnfree = true;
      overlays = [ (import ./overlays/unstable-pins.nix { inherit inputs; }) ];
    };
  in
  {
    formatter.${system} = nixpkgs.legacyPackages.${system}.alejandra;

    # -------------------------------------------------------------------------
    # Project templates — bootstrap a new project with:
    #   nix flake init -t /path/to/nix-config#python
    # -------------------------------------------------------------------------
    templates = {
      python = {
        path        = ./templates/python;
        description = "Python devenv: APIs, scraping, data analysis + Docker";
      };
      mkdocs = {
        path        = ./templates/mkdocs;
        description = "MkDocs documentation site for Cloudflare Pages";
      };
    };

    overlays = import ./overlays { inherit inputs; };

    # Intel i5-1155G7 laptop, i3 (X11).
    nixosConfigurations.thoth = nixpkgs.lib.nixosSystem {
      inherit system;
      specialArgs = {
        inherit inputs outputs pkgs-unstable;
      };
      modules = [
        ./hosts/thoth
      ];
    };

    # NixOS attacker VM — reproducible variant alongside the Kali golden image.
    # Evaluate/introspect here; build the disk via packages.lab-attacker.
    nixosConfigurations.lab-attacker = nixpkgs.lib.nixosSystem {
      inherit system;
      specialArgs = { inherit inputs outputs pkgs-unstable; };
      modules = [ ./lab/nixos-attacker/configuration.nix ];
    };

    # `nix build .#lab-attacker` -> a qcow2 to promote to a lab golden image.
    # Uses the native nixpkgs image builder (nixos-generators was upstreamed
    # in 25.05), so no extra flake input is needed.
    packages.${system}.lab-attacker =
      self.nixosConfigurations.lab-attacker.config.system.build.images.qemu;
  };
}
