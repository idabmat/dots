{
  pkgs,
  lib,
  users,
  hyprland,
  ...
}:
{
  nixpkgs = {
    config = {
      allowUnfree = true;
      rocmSupport = true;
    };
    overlays = [
      (final: prev: {
        # Use system aws-lc: https://github.com/NixOS/nixpkgs/issues/570938
        ashell = prev.ashell.overrideAttrs (old: {
          buildInputs = (old.buildInputs or [ ]) ++ [ final.aws-lc ];
        });
        # Shared with the Home Manager user service; uses this host's ROCm PyTorch.
        comfyui =
          (prev.comfyui.override {
            extraPackages = ps: [
              (ps.comfyui-manager.overrideAttrs (old: {
                # Nix owns Python dependencies; Manager manages downloaded assets.
                postPatch = (old.postPatch or "") + ''
                  substituteInPlace comfyui_manager/prestartup_script.py \
                    --replace-fail 'pip_fixer.fix_broken()' '# Python dependencies are managed by Nix.'
                '';
              }))
            ];
          }).overrideAttrs
            (old: {
              # 0.45.4 otherwise overrides the FP8 CLI choice with Klein's file dtype.
              patches = (old.patches or [ ]) ++ [ ./comfyui-klein-fp8.patch ];
            });
      })
    ];
  };

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      substituters = [ "https://hyprland.cachix.org" ];
      trusted-substituters = [ "https://hyprland.cachix.org" ];
      trusted-public-keys = [ "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc=" ];
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
    optimise = {
      automatic = true;
    };
  };

  imports = [
    ./hardware-configuration.nix
  ];

  boot = {
    extraModprobeConfig = ''
      options cfg80211 ieee80211_regdom="PT"
    '';
    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 10;
      };
      efi = {
        canTouchEfiVariables = true;
      };
    };
    kernelPackages = pkgs.linuxPackages_latest;
    kernelParams = [
      "amd_pstate=active"
      # Strix Halo: let the iGPU map 20 GiB of system RAM as GTT (pages × 4 KiB).
      # The default (~13.5 GiB) leaves too little room for model weights + KV.
      # This is an allocation limit, not extra RAM; the CPU and GPU share 32 GiB.
      # amdgpu.gttsize is deprecated upstream in favour of this knob.
      "ttm.pages_limit=5242880"
    ];
    initrd = {
      kernelModules = [
        "vfat"
        "nls_cp437"
        "nls_iso8859-1"
        "usbhid"
      ];
      luks = {
        devices = {
          "nixos-enc" = {
            device = "/dev/nvme0n1p2";
            crypttabExtraOpts = [ "fido2-device=auto" ];
          };
        };
      };
    };
  };

  hardware = {
    wirelessRegulatoryDatabase = true;
    graphics = {
      enable = true;
      enable32Bit = true;
    };
    bluetooth = {
      enable = true;
      powerOnBoot = true;
      package = pkgs.bluez;
    };
    xpadneo = {
      enable = true;
    };
    keyboard = {
      zsa = {
        enable = true;
      };
    };
    sensor = {
      iio = {
        enable = true;
      };
    };
    i2c = {
      enable = true;
    };
  };

  networking = {
    hostName = "nixtab";
    networkmanager = {
      enable = true;
    };
    firewall = {
      checkReversePath = "loose";
    };
  };

  time = {
    timeZone = "Europe/Lisbon";
  };

  i18n = {
    defaultLocale = "en_US.UTF-8";
    extraLocaleSettings = {
      LC_TIME = "en_IE.UTF-8";
    };
  };

  security = {
    rtkit = {
      enable = true;
    };
    pam = {
      services = {
        hyprlock = { };
      };
    };
  };

  users = {
    users = lib.attrsets.mapAttrs (name: value: {
      isNormalUser = true;
      shell = pkgs.zsh;
      extraGroups = [
        "input"
        "networkmanager"
        "wheel"
        "docker"
      ];
    }) users;
  };

  environment = {
    systemPackages = with pkgs; [
      neovim
      clinfo
      vulkan-tools
      rocmPackages.rocm-smi
    ];
    shells = with pkgs; [
      zsh
    ];
    variables = {
      AMD_VULKAN_ICD = "RADV";
    };
  };

  programs = {
    appimage = {
      enable = true;
      binfmt = true;
    };
    hyprland = {
      enable = true;
      package = hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland;
      portalPackage = hyprland.packages.${pkgs.stdenv.hostPlatform.system}.xdg-desktop-portal-hyprland;
      withUWSM = true;
    };
    zsh = {
      enable = true;
    };
    steam = {
      enable = true;
      gamescopeSession = {
        enable = true;
      };
    };
  };

  systemd = {
    services = {
      supergfxd.path = [ pkgs.pciutils ];
      xhci-resume-fix =
        let
          dev = "0000:c4:00.4";
          rebind = pkgs.writeShellScript "xhci-rebind" ''
            echo ${dev} > /sys/bus/pci/drivers/xhci_hcd/unbind 2>/dev/null || true
            echo ${dev} > /sys/bus/pci/drivers/xhci_hcd/bind
          '';
          unbind = pkgs.writeShellScript "xhci-unbind" ''
            echo ${dev} > /sys/bus/pci/drivers/xhci_hcd/unbind 2>/dev/null || true
          '';
        in
        {
          description = "Rebind xHCI controller ${dev} around suspend to fix webcam resume";
          before = [ "sleep.target" ];
          after = [
            "suspend.target"
            "hibernate.target"
            "hybrid-sleep.target"
            "suspend-then-hibernate.target"
          ];
          wantedBy = [
            "sleep.target"
            "suspend.target"
            "hibernate.target"
            "hybrid-sleep.target"
            "suspend-then-hibernate.target"
          ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = rebind;
            ExecStop = unbind;
          };
        };
    };
  };

  services = {
    supergfxd = {
      enable = true;
    };
    upower = {
      enable = true;
    };
    asusd = {
      enable = true;
    };
    tailscale = {
      enable = true;
      useRoutingFeatures = "client";
    };
    pipewire = {
      enable = true;
      pulse = {
        enable = true;
      };
      alsa = {
        enable = true;
        support32Bit = true;
      };
    };
    resolved = {
      enable = true;
    };
    greetd = {
      enable = true;
      settings = {
        default_session = {
          command = "${pkgs.tuigreet}/bin/tuigreet --time --remember-session";
          user = "greeter";
        };
      };
    };
    pcscd = {
      enable = true;
    };
    udev = {
      packages = [
        pkgs.yubikey-personalization
        # xpadneo presents Bluetooth Xbox pads as 045e:028e (wired Xbox 360) so
        # SDL applies the 360 evdev mapping. steam-devices' 60-steam-input.rules
        # tags hidraw nodes of some pads (e.g. Elite Series 2, *045E:0B22*) with
        # uaccess, and Steam's SDL then opens that hidraw with its wired-USB
        # Xbox 360 HIDAPI driver instead of evdev: that pad never produces input,
        # and SDL drops every other evdev joystick with the same 045e:028e IDs as
        # "already handled by HIDAPI". Strip uaccess from hidraw nodes owned by
        # xpadneo so Steam only sees the pads through evdev. Must sort after
        # 60-steam-input.rules and before 73-seat-late.rules (uaccess builtin).
        (pkgs.writeTextFile {
          name = "xpadneo-no-hidraw-udev-rules";
          destination = "/etc/udev/rules.d/71-xpadneo-no-hidraw.rules";
          text = ''
            KERNEL=="hidraw*", SUBSYSTEM=="hidraw", DRIVERS=="xpadneo", TAG-="uaccess", MODE="0600"
          '';
        })
      ];
    };
    blueman = {
      enable = true;
    };
  };

  virtualisation = {
    spiceUSBRedirection = {
      enable = true;
    };
    docker = {
      enable = false;
      rootless = {
        enable = true;
        setSocketVariable = true;
        daemon = {
          settings = {
            dns = [
              "1.1.1.1"
              "8.8.8.8"
            ];
          };
        };
      };
    };
  };

  system.stateVersion = "24.11";
}
