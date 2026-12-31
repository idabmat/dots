{
  config,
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
        # llama.cpp 1.2.0 downloads Shaderc while building the Vulkan backend, which the
        # sandbox blocks. Prefetch the pinned sources as upstream's .devops/nix/package.nix
        # does; drop once nixpkgs sets GGML_VULKAN_SHADERC_SOURCE_DIR itself.
        # rocmSupport would also build the unused HIP backend: ~20 min of kernels, and
        # on gfx1151 it generates tokens ~35% slower than Vulkan.
        llama-cpp-vulkan =
          (prev.llama-cpp-vulkan.override {
            llama-cpp = prev.llama-cpp.override { rocmSupport = false; };
          }).overrideAttrs
            (
              old:
              let
                archives = lib.mapAttrs (_: final.fetchurl) (
                  lib.importJSON "${old.src}/ggml/src/ggml-vulkan/cmake/shaderc/sources.json"
                );
                shadercSources = final.runCommand "ggml-vulkan-shaderc-sources" { } ''
                  unpack() {
                    mkdir -p "$2"
                    tar -xzf "$1" --strip-components=1 -C "$2"
                  }
                  unpack ${archives.shaderc} "$out"
                  unpack ${archives.glslang} "$out/third_party/glslang"
                  unpack ${archives.spirv-tools} "$out/third_party/spirv-tools"
                  unpack ${archives.spirv-headers} "$out/third_party/spirv-headers"
                '';
              in
              {
                cmakeFlags = (old.cmakeFlags or [ ]) ++ [
                  (lib.cmakeFeature "GGML_VULKAN_SHADERC_SOURCE_DIR" "${shadercSources}")
                ];
              }
            );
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
      # Strix Halo: let the iGPU map 24 GiB of system RAM as GTT (pages × 4 KiB).
      # The default (~13.5 GiB) leaves too little room for model weights + KV.
      # This is an allocation limit, not extra RAM; the CPU and GPU share 32 GiB.
      # With a model loaded, ~6.5 GiB remains for the desktop; the rest swaps.
      # amdgpu.gttsize is deprecated upstream in favour of this knob.
      # The BIOS GPU reservation (VRAM) is expected to be 512 MiB, leaving GTT
      # as almost all GPU memory. The firmware sometimes resets it to 4 GiB;
      # `journalctl -k -g 'Detected VRAM'` shows the value for the current boot.
      "ttm.pages_limit=6291456"
    ];
    initrd = {
      luks = {
        devices = {
          "nixos-enc" = {
            device = "/dev/disk/by-uuid/43931b47-72ca-4df4-ad1f-f4cd9b0c21d1";
            # Without this the weekly fstrim cannot reach the root filesystem.
            allowDiscards = true;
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

  powerManagement = {
    # The ITE8353 sensor hub (accelerometer) stops reporting after resume;
    # rebinding its driver brings it back.
    resumeCommands = ''
      echo i2c-ITE8353:00 > /sys/bus/i2c/drivers/i2c_hid_acpi/unbind
      echo i2c-ITE8353:00 > /sys/bus/i2c/drivers/i2c_hid_acpi/bind
    '';
  };

  networking = {
    hostName = "nixtab";
    networkmanager = {
      enable = true;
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
      u2f = {
        settings = {
          # Registered with `pamu2fcfg`; holds only public key data.
          authfile = "${./u2f_keys}";
        };
      };
      services = {
        # Unlocking needs the password, then a YubiKey touch. hyprlock runs
        # PAM as soon as it locks, so ask for the password first and stop on
        # a wrong one; only then wait for the touch.
        hyprlock = {
          u2f = {
            enable = true;
            control = "required";
          };
          rules = {
            auth = {
              unix = {
                control = lib.mkForce "requisite";
              };
              u2f = {
                order = config.security.pam.services.hyprlock.rules.auth.unix.order + 10;
              };
              # Both factors are required, so nothing may fall through to deny.
              deny = {
                enable = false;
              };
            };
          };
        };
        login = {
          u2f = {
            enable = true;
            control = "required";
          };
        };
      };
    };
  };

  users = {
    users = lib.attrsets.mapAttrs (name: value: {
      isNormalUser = true;
      shell = pkgs.zsh;
      extraGroups = [
        "networkmanager"
        "wheel"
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
    tmpfiles = {
      settings = {
        # Suspend sometimes hangs and needs a hard reset. pm_trace saves the
        # last device the suspend or resume code touched in the RTC clock, and
        # the next boot logs it (`journalctl -b -k -g 'Magic number|hash matches'`).
        # The RTC keeps ticking, so the hash only survives a reset within about
        # three minutes of the hang. It also scrambles the clock until NTP
        # fixes it and makes device suspend synchronous. Remove once the
        # culprit is found.
        "10-pm-trace" = {
          "/sys/power/pm_trace" = {
            w = {
              argument = "1";
            };
          };
        };
      };
    };
  };

  services = {
    upower = {
      enable = true;
    };
    fwupd = {
      enable = true;
    };
    hardware = {
      bolt = {
        enable = true;
      };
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
          command = "${pkgs.tuigreet}/bin/tuigreet --time --remember-session --sessions ${config.services.displayManager.sessionData.desktops}/share/wayland-sessions";
          user = "greeter";
        };
        # Log the host's single user straight into Hyprland once per boot;
        # logging out falls back to tuigreet. The LUKS unlock still guards boot.
        initial_session = {
          command = "${config.programs.uwsm.package}/bin/uwsm start hyprland-uwsm.desktop";
          user = lib.head (lib.attrNames users);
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
        # OpenFlow (users/me/openflow.nix) opens each half of the Naya Create
        # (vendor 37d1) as a USB serial port, which belongs to root and dialout.
        # These are the lines of upstream's build/linux/70-openflow.rules: keep
        # ModemManager from probing the keyboard, and give the seat user access.
        # Must sort before 73-seat-late.rules (uaccess builtin).
        (pkgs.writeTextFile {
          name = "openflow-udev-rules";
          destination = "/etc/udev/rules.d/70-openflow.rules";
          text = ''
            ACTION!="remove", SUBSYSTEMS=="usb", ATTRS{idVendor}=="37d1", ENV{ID_MM_DEVICE_IGNORE}="1"
            ACTION!="remove", SUBSYSTEM=="tty", ATTRS{idVendor}=="37d1", TAG+="uaccess"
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
