# Wispr Flow — AI voice dictation (Electron 43). Not in nixpkgs.
#
# Upstream's install.sh drops a self-updating AppImage in ~/.local/share and
# writes its own desktop/autostart entries. We vendor the AppImage instead so
# Nix owns the version, and skip the script's two system steps: the AppArmor
# profile is only needed where the kernel restricts unprivileged user
# namespaces (Ubuntu 23.10+, not NixOS), and wtype/wl-clipboard come from
# extraPkgs below rather than apt.
#
# The in-app updater cannot replace a read-only store path, so it will fail
# quietly — bump this file instead, and don't let it sideload a newer build
# over Nix's Electron (the Obsidian asar failure mode).
#
# Update procedure on a new release:
#   1. Read the signed release feed — version, filename and sha256 are all in it:
#        curl -s https://dl.wisprflow.com/wispr-flow/linux/x64/latest.json
#   2. Bump version below and convert that sha256 to SRI for src.hash:
#        nix hash convert --hash-algo sha256 --to sri <SHA256>
#      The feed's Ed25519 signature covers version, url and sha256, so a hash
#      taken from it is already vouched for by the release key.
#
# Upstream: https://wisprflow.ai — docs https://docs.wisprflow.ai

{ lib, appimageTools, fetchurl, wtype, wl-clipboard }:

let
  pname = "wispr-flow";
  version = "1.6.1865";

  src = fetchurl {
    url = "https://dl.wisprflow.com/wispr-flow/linux/x64/WisprFlow-${version}-x64.AppImage";
    hash = "sha256-ywNdOn9X0aLAohSmaxDbMKKplDsfIS6LLJJgkerRN+c=";
  };

  contents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  # On Wayland outside GNOME/KDE — i.e. Sway — Flow pastes by shelling out to
  # wtype and wl-copy, and its `command -v` only sees this FHS env's PATH.
  extraPkgs = _: [ wtype wl-clipboard ];

  # Ship upstream's own entry: the wispr-flow:// handler and StartupWMClass in
  # it are what the dock and the sign-in redirect match on.
  extraInstallCommands = ''
    install -Dm444 ${contents}/ai.wispr.Flow.desktop -t $out/share/applications
    install -Dm444 ${contents}/usr/share/icons/hicolor/512x512/apps/wispr-flow.png \
      -t $out/share/icons/hicolor/512x512/apps
    substituteInPlace $out/share/applications/ai.wispr.Flow.desktop \
      --replace-fail 'Exec=AppRun' 'Exec=${pname}'
  '';

  meta = {
    description = "AI voice dictation that types into any application";
    homepage = "https://wisprflow.ai";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  };
}
