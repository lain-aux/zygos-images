{ config, lib, pkgs, ... }:

# NixOS Plasma Mobile, aarch64, as a container rootfs for Droidspaces.
#
# Boots as a container (systemd as PID 1, no kernel, no bootloader), keeps the
# whole Nix store so nothing has to be downloaded inside the container, and ships
# a zygone launcher that starts Plasma Mobile on the socket zygone hands it.
#
# Built with nixos-25.11. The image produced from this file:
#   plasma-mobile-zygone-nixos-aarch64.tar.gz
#   sha256 eb95bf8ea61983b6f63712ed65a27559a9042383c21b2cb6a5863641336024bb
#   3,161,725,642 bytes

{
  system.stateVersion = "25.11";

  nixpkgs.hostPlatform = "aarch64-linux";
  nixpkgs.config.allowUnfree = true;

  # Container rootfs: no kernel, no bootloader, systemd as PID 1.
  boot.isContainer = true;
  boot.loader.grub.enable = false;

  networking.hostName = "nixos-phone";
  networking.useDHCP = false;
  networking.firewall.enable = false;
  time.timeZone = "Europe/London";

  # Accounts: aux (uid 1000) and root, both usable for the desktop.
  users.mutableUsers = false;
  users.users.aux = {
    isNormalUser = true;
    uid = 1000;
    extraGroups = [ "wheel" "video" "render" "input" "audio" "plugdev" "networkmanager" ];
    password = "1234";
  };
  users.users.root.password = "1234";
  security.sudo.wheelNeedsPassword = false;

  # Plasma Mobile.
  services.xserver.enable = true;
  services.desktopManager.plasma6.enable = true;
  services.displayManager.sddm.enable = false;

  environment.systemPackages = with pkgs; [
    kdePackages.plasma-mobile
    kdePackages.plasma-workspace
    kdePackages.kwin
    kdePackages.plasma-nm
    kdePackages.plasma-pa
    kdePackages.breeze-icons
    kdePackages.qtsensors
    kdePackages.qtwayland
    dbus
    pipewire
    wireplumber
    xdg-desktop-portal
    kdePackages.xdg-desktop-portal-kde
    mesa
    fontconfig
    dejavu_fonts
    noto-fonts
    bash
    coreutils
    util-linux
    procps
    vim
    git
    curl
    htop
    nano
    less
  ];

  fonts.fontconfig.enable = true;

  services.dbus.enable = true;
  services.pipewire.enable = true;
  services.pipewire.alsa.enable = true;
  services.pipewire.pulse.enable = true;

  # Launcher in the same shape as the zygone images: start the Plasma Mobile
  # session against whatever Wayland socket the container was given.
  environment.etc."zygone-desktop".text = ''
    #!/bin/sh
    # Start Plasma Mobile on the Wayland socket passed in by zygone.
    : "''${XDG_RUNTIME_DIR:=/run/user/$(id -u)}"
    export XDG_RUNTIME_DIR
    : "''${WAYLAND_DISPLAY:=/run/zygone/wayland-0}"
    export WAYLAND_DISPLAY
    export XDG_SESSION_TYPE=wayland
    export XDG_CURRENT_DESKTOP=KDE
    export KDE_FULL_SESSION=true
    exec ${pkgs.kdePackages.plasma-mobile}/bin/startplasmamobile
  '';

  environment.etc."profile.d/zygone.sh".text = ''
    export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    export WAYLAND_DISPLAY="''${WAYLAND_DISPLAY:-/run/zygone/wayland-0}"
  '';

  # No nix daemon inside the container; the store is the image.
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
}
