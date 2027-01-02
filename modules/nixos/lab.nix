{
  lib,
  pkgs,
  ...
}: let
  # The `lab` CLI (lab/bin/lab) with its runtime deps pinned. shellcheck gates
  # the build, so the script stays lint-clean.
  labCli = pkgs.writeShellApplication {
    name = "lab";
    runtimeInputs = with pkgs; [
      libvirt # virsh
      qemu # qemu-img
      virt-viewer
      guestfs-tools # virt-customize — bakes i3 + SCRT into the golden image
      p7zip # Kali .7z image
      xorriso # virtio-win ISO
      quickemu # Windows install media (quickget)
      curl
      coreutils
      findutils
      gnused
      gawk
      util-linux
    ];
    runtimeEnv = {
      LIBVIRT_DEFAULT_URI = "qemu:///system";
      VIRTIO_WIN = "${pkgs.virtio-win}";
      LAB_PROVISION_DIR = "${../../lab/provision}";
      # NixOS ships the libguestfs appliance separately and can't build one at
      # runtime; virt-customize needs this to find it, else guestfs_launch fails.
      LIBGUESTFS_PATH = "${pkgs.libguestfs-appliance}";
    };
    text = builtins.readFile ../../lab/bin/lab;
  };
in {
  # libvirt/KVM host. swtpm gives Windows guests an emulated TPM 2.0; virtiofsd
  # backs the --workspace folder passthrough. OVMF/secure-boot firmware is
  # auto-wired in 26.05 (the old qemu.ovmf option was removed), so UEFI guests
  # just set <os firmware='efi'>.
  virtualisation.libvirtd = {
    enable = true;
    onBoot = "ignore"; # lab VMs are transient; never autostart on boot
    qemu = {
      swtpm.enable = true;
      vhostUserPackages = [pkgs.virtiofsd];
      # qemu runs as root, so libvirt's chown-on-start gains nothing and its
      # restore leaves the golden images root:root (unwritable by the user).
      verbatimConfig = ''
        namespaces = []
        dynamic_ownership = 0
      '';
    };
  };

  # libvirtd wires insecure cloud-hypervisor (GHSA-v7p5-939x-236r) into virtchd; qemu driver only.
  systemd.services.virtchd.path = lib.mkForce [];

  programs.virt-manager.enable = true;
  virtualisation.spiceUSBRedirection.enable = true;

  users.users.fr3d.extraGroups = ["libvirtd" "kvm"];

  environment.systemPackages =
    [labCli]
    ++ (with pkgs; [
      virt-viewer # SPICE console
      spice-gtk
      guestfs-tools # virt-customize / virt-sysprep on golden images
      virtio-win # Windows guest drivers (source for the virtio ISO)
    ]);

  # Storage for golden images + ephemeral overlays. Group-writable by libvirtd
  # so the user (in that group) can create overlays while root-qemu reads them.
  systemd.tmpfiles.rules = [
    "d /var/lib/lab 0750 root libvirtd -"
    "d /var/lib/lab/images 2770 root libvirtd -"
    "d /var/lib/lab/iso 2770 root libvirtd -"
  ];

  # Define + autostart the two lab networks from the committed XML. Idempotent:
  # re-defining an existing network just refreshes it.
  systemd.services.libvirt-lab-networks = {
    description = "Define lab libvirt networks (isolated + NAT)";
    after = ["libvirtd.service"];
    requires = ["libvirtd.service"];
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    path = [pkgs.libvirt];
    script = let
      isolated = ../../lab/networks/lab-isolated.xml;
      nat = ../../lab/networks/lab-nat.xml;
      define = name: xml: ''
        virsh net-define ${xml}
        virsh net-autostart ${name}
        virsh net-start ${name} 2>/dev/null || true
      '';
    in ''
      ${define "lab-isolated" isolated}
      ${define "lab-nat" nat}
    '';
  };
}
