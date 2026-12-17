{
  config,
  pkgs,
  lib,
  hyprland,
  hyprgrass,
  expert,
  ...
}:
let
  defaultFont = "Noto";
  liveDir = dir: config.lib.file.mkOutOfStoreSymlink "/home/me/.config/home-manager/users/me/${dir}";
  llamaCpp = {
    host = "127.0.0.1";
    # 8080 collides with project dev servers.
    port = 9931;
    alias = "qwen4-35b-a3b";
    # Only 10 of Qwen4's 40 layers keep a KV cache: ~11.5 KiB/token at q8_0.
    # 192k fits beside the IQ4_XS weights in the 24 GiB GTT limit.
    # Weights, KV, checkpoints and compute buffers still share RAM with the OS.
    contextSize = 196608;
  };
  yazi-theme = pkgs.fetchFromGitHub {
    owner = "rose-pine";
    repo = "yazi";
    rev = "c89d745573d4fcfe0550fe6646f9f9ab1c0e51db";
    sha256 = "sha256-9e3dXViWl1rK9BPrGAFfs9ZL/tsG6Njz6ksuU6AIrFY=";
  };
  lsd-theme = pkgs.fetchFromGitHub {
    owner = "nolight132";
    repo = "rose-pine-lsd";
    rev = "d2198e814c5bf11813e6ec7e27501413ed9ed3c1";
    sha256 = "sha256-Vbzt2aSnyGZZ42gUNmPWVvewjZQ88U3k15xxXxofcNM=";
  };
  rose-pine-icons = pkgs.fetchFromGitHub {
    owner = "Henriquehnnm";
    repo = "rose-pine-icon-theme";
    rev = "51c07b246f08fce01ac33a724c735e90629e8ae5";
    sha256 = "sha256-/CGj07sgM4kGQVRSW//tyYrRzh5puPTONLxWPNzeZNM=";
  };
in
{
  home = {
    username = "me";
    homeDirectory = "/home/me";
    stateVersion = "24.11";
    shell = {
      enableZshIntegration = true;
    };
    packages = with pkgs; [
      # System and file utilities
      nautilus
      ps
      unzip

      # Authentication
      yubikey-manager
      yubioath-flutter

      # Communication
      slack

      # Clipboard and emoji
      bemoji
      cliphist
      wl-clipboard

      # Media and graphics
      gimp
      imv
      mplayer

      # Screenshots and screen recording
      grim
      kooha
      slurp

      # Hardware and media controls
      bluetui
      brightnessctl
      pavucontrol
      playerctl

      # Desktop and touch input
      # Remove once hyprgrass adopts Hyprland's namespaced manager APIs.
      (hyprgrass.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace src/*.{cpp,hpp} \
            --replace-quiet 'src/managers/input/' 'src/input/' \
            --replace-quiet 'CTrackpadGestures' 'Input::Trackpad::CTrackpadGestures' \
            --replace-quiet 'g_pTrackpadGestures' 'Input::Trackpad::gestures()' \
            --replace-quiet 'g_pInputManager' 'Input::mgr()'
          substituteInPlace src/GestureManager.cpp \
            --replace-fail 'src/managers/SeatManager.hpp' 'src/seat/SeatManager.hpp' \
            --replace-fail 'src/managers/fullscreen/' 'src/fullscreen/' \
            --replace-fail 'g_pCompositor' 'Core::compositor()' \
            --replace-fail 'g_pSessionLockManager' 'SessionLock::mgr()' \
            --replace-fail 'g_layoutManager' 'Layout::mgr()' \
            --replace-fail 'g_pUnifiedWorkspaceSwipe' 'Input::workspaceSwipe()' \
            --replace-fail 'g_pSeatManager' 'Seat::mgr()'
        '';
      }))
      nwg-drawer
      swaynotificationcenter
      wvkbd

      # Themes, fonts, and Qt integration
      adw-gtk3
      adwaita-icon-theme
      kdePackages.qt6ct
      kdePackages.qtwayland
      nerd-fonts.caskaydia-cove
      noto-fonts
      rose-pine-cursor

      # Virtualization
      quickemu

      # Keyboard configuration
      (callPackage ./openflow.nix {
        # The monitors run at scale 1, so scale the app like Chromium below.
        commandLineArgs = "--force-device-scale-factor=1.6";
      })

      # Harness
      amp-cli
      (callPackage ./amp-desktop.nix {
        # The monitors run at scale 1, so scale the app like Chromium below.
        commandLineArgs = "--force-device-scale-factor=1.6";
      })
    ];
    pointerCursor = {
      enable = true;
      gtk = {
        enable = true;
      };
      package = pkgs.rose-pine-cursor;
      name = "BreezeX-RosePine-Linux";
      size = 32;
    };
  };

  gtk = {
    enable = true;
    theme = {
      package = pkgs.callPackage ./rose-pine.nix { };
      name = "rose-pine";
    };
    colorScheme = "dark";

    iconTheme = {
      name = "RoséPine";
    };

    font = {
      name = defaultFont;
    };

    gtk3 = {
      extraConfig = {
        gtk-application-prefer-dark-theme = true;
      };
    };
    gtk4 = {
      theme = config.gtk.theme;
    };
  };

  dconf = {
    enable = true;
    settings = {
      "org/gnome/desktop/interface" = {
        color-scheme = "prefer-dark";
      };
    };
  };

  programs = {
    home-manager = {
      enable = true;
    };
    ashell = {
      enable = true;
      systemd = {
        enable = true;
      };
      settings = {
        appearance = {
          font_name = defaultFont;
          scale_factor = 1.5;
          bar = {
            surface = "solid";
          };
        };
        region = "en_IE";
        modules = {
          left = [ "Workspaces" ];
          center = [ "Tempo" ];
          right = [
            "SystemInfo"
            "MediaPlayer"
            [
              "Tray"
              "Settings"
            ]
          ];
        };
      };
    };
    fastfetch = {
      enable = true;
    };
    ripgrep = {
      enable = true;
      arguments = [
        "--smart-case"
      ];
    };
    lsd = {
      enable = true;
      colors = "${lsd-theme}/colors.yaml";
    };
    jq = {
      enable = true;
    };
    discord = {
      enable = true;
      settings = {
        BACKGROUND_COLOR = "#000000";
        chromiumSwitches = { };
        IS_MAXIMIZED = true;
        IS_MINIMIZED = false;
        offloadAdmControls = true;
        enableHardwareAcceleration = true;
        openH264Enabled = true;
      };
    };
    jujutsu = {
      enable = true;
      settings = {
        user = {
          email = "igor@talimhq.com";
          name = "Igor de Alcantara Barroso";
        };
        signing = {
          behavior = "own";
          backend = "gpg";
          key = "794A41BA3DBE9931";
        };
        ui = {
          default-command = "log";
        };
      };
    };
    git = {
      settings = {
        user = {
          email = "igor@talimhq.com";
          name = "Igor de Alcantara Barroso";
        };
        github = {
          user = "idabmat";
        };
        pull = {
          rebase = false;
        };
        merge = {
          conflictstyle = "diff3";
        };
        init = {
          defaultBranch = "main";
        };
      };
      enable = true;
      signing = {
        key = "794A41BA3DBE9931";
        signByDefault = true;
        format = "openpgp";
      };
    };
    delta = {
      enable = true;
      enableGitIntegration = true;
      enableJujutsuIntegration = true;
      options = {
        side-by-side = true;
      };
    };
    gpg = {
      enable = true;
      scdaemonSettings = {
        disable-ccid = true;
      };
    };
    ssh = {
      enable = true;
      enableDefaultConfig = false;
      settings = {
        "*" = {
          # Post-quantum hybrid key exchange only: refuse servers that would
          # fall back to classical ECDH (harvest now, decrypt later).
          # The @openssh.com name covers OpenSSH 8.5 to 9.8 servers.
          KexAlgorithms = [
            "mlkem768x25519-sha256"
            "sntrup761x25519-sha512"
            "sntrup761x25519-sha512@openssh.com"
          ];
        };
      };
    };
    zsh = {
      enable = true;
      shellAliases = {
        ag = "rg";
        cd = "z";
        cat = "bat";
        jjd = "jj diff";
        tree = "lsd --tree";
      };
      oh-my-zsh = {
        enable = true;
        plugins = [
          "git"
          "terraform"
          "aws"
        ];
      };
      plugins = [
        {
          name = "powerlevel10k";
          src = "${pkgs.zsh-powerlevel10k}/share/zsh-powerlevel10k/";
          file = "powerlevel10k.zsh-theme";
        }
      ];
      initContent = lib.mkOrder 1000 ''
        source ${./p10k.zsh}
      '';
    };
    ghostty = {
      enable = true;
      # Ghostty injects its shell integration itself. The .zshrc hook would also
      # run inside tmux (which inherits GHOSTTY_RESOURCES_DIR) and corrupt the
      # p10k prompt by rewriting the newlines in PS1.
      enableZshIntegration = false;
      settings = {
        window-decoration = false;
        gtk-tabs-location = "bottom";
        gtk-single-instance = true;
        font-family = "CaskaydiaCove Nerd Font Mono";
        font-size = 21;
        theme = "Rose Pine";
        background-opacity = 0.9;
        keybind = [
          "unconsumed:ctrl+tab=unbind"
          "unconsumed:ctrl+shift+tab=unbind"
        ];
      };
    };
    tmux = {
      enable = true;
      shell = "${pkgs.zsh}/bin/zsh";
      prefix = "C-a";
      baseIndex = 1;
      clock24 = true;
      keyMode = "vi";
      shortcut = "a";
      mouse = true;
      terminal = "tmux-256color";
      escapeTime = 0;
      plugins = with pkgs.tmuxPlugins; [
        {
          plugin = vim-tmux-navigator;
          extraConfig = ''
            set -g @vim_navigator_mapping_left "C-n"
            set -g @vim_navigator_mapping_down "C-e"
            set -g @vim_navigator_mapping_up "C-i"
            set -g @vim_navigator_mapping_right "C-o"
          '';
        }
        {
          plugin = rose-pine;
          extraConfig = ''
            set -g @rose_pine_variant 'main'
          '';
        }
      ];
      extraConfig = ''
        set -ag terminal-overrides ",*:RGB"
        set -g allow-passthrough all
        set -g focus-events
        set -s extended-keys on
        bind C-a last-window
        bind -r N resize-pane -L 6
        bind -r E resize-pane -D 5
        bind -r I resize-pane -U 5
        bind -r O resize-pane -R 5
        bind v split-window -h
        bind s split-window -v
        bind -n C-Tab next-window
        bind -n C-BTab previous-window
        bind C-u copy-mode
        bind -T copy-mode-vi C-v send-keys -X begin-selection
        bind -T copy-mode-vi y send-keys -X copy-pipe-and-cancel
      '';
    };
    firefox = {
      enable = true;
      configPath = "${config.xdg.configHome}/mozilla/firefox";
      profiles = {
        me = { };
      };
      policies = {
        DisableAppUpdate = true;
        DisableFirefoxStudies = true;
        DisableTelemetry = true;
        DontCheckDefaultBrowser = true;
        FirefoxHome = {
          SponsoredStories = false;
          SponsoredTopSites = false;
          Stories = false;
        };
        GenerativeAI = {
          Enabled = false;
        };
        SearchEngines = {
          Remove = [ "Perplexity" ];
        };
      };
      nativeMessagingHosts = [ pkgs.web-eid-app ];
    };
    chromium = {
      enable = true;
      commandLineArgs = [
        "--force-device-scale-factor=1.6"
        "--enable-features=UseOzonePlatform"
        "--ozone-platform=wayland"
      ];
      dictionaries = [
        pkgs.hunspellDictsChromium.en-gb
        pkgs.hunspellDictsChromium.fr-fr
      ];
      extensions = [
        { id = "ddkjiahejlhfcafbddmgiahcphecmpfh"; } # ublock
        { id = "nngceckbapebfimnlniiiahkandclblb"; } # bitwarden
        { id = "ncibgoaomkmdpilpocfeponihegamlic"; } # web eid
        { id = "bkdgflcldnnnapblkhphbgpggdiikppg"; } # duckduckgo
        { id = "cnclkfmjefmdhpdelbalcjohfnnkccja"; } # linear
      ];
      nativeMessagingHosts = [ pkgs.web-eid-app ];
    };
    btop = {
      enable = true;
      settings = {
        color_theme = "TTY";
        base_10_sizes = true;
      };
    };
    zoxide = {
      enable = true;
    };
    bat = {
      enable = true;
      themes = {
        rose-pine = {
          src = yazi-theme;
          file = "flavors/rose-pine.yazi/tmtheme.xml";
        };
      };
      config = {
        theme = "rose-pine";
      };
    };
    direnv = {
      enable = true;
      nix-direnv = {
        enable = true;
      };
    };
    fzf = {
      enable = true;
      colors = {
        "fg" = "#908caa";
        "bg" = "#191724";
        "hl" = "#ebbcba";
        "fg+" = "#e0def4";
        "bg+" = "#26233a";
        "hl+" = "#ebbcba";
        "border" = "#403d52";
        "header" = "#31748f";
        "gutter" = "#191724";
        "spinner" = "#f6c177";
        "info" = "#9ccfd8";
        "pointer" = "#c4a7e7";
        "marker" = "#eb6f92";
        "prompt" = "#908caa";
      };
      changeDirWidget = {
        options = [ "--preview 'lsd --tree -C {} | head -200'" ];
      };
      fileWidget = {
        options = [ "--preview 'head {}'" ];
      };
      historyWidget = {
        options = [
          "--sort"
          "--exact"
        ];
      };
    };
    neovim = {
      enable = true;
      defaultEditor = true;
      viAlias = true;
      vimAlias = true;
      withRuby = false;
      withPython3 = false;
      initLua = ''
        vim.opt.rtp:prepend(vim.fn.expand("~/.config/my-nvim"))
        dofile(vim.fn.expand("~/.config/my-nvim/init.lua"))
      '';
      plugins = with pkgs.vimPlugins; [
        codecompanion-nvim
        cmp-buffer
        cmp-cmdline
        cmp-path
        cmp-nvim-lsp
        cmp_luasnip
        csvview-nvim
        rose-pine
        gitsigns-nvim
        hardtime-nvim
        lualine-nvim
        luasnip
        mkdir-nvim
        nvim-autopairs
        nvim-cmp
        nvim-lspconfig
        (nvim-treesitter.withPlugins (p: [
          p.bash
          p.css
          p.dockerfile
          p.elixir
          p.gitcommit
          p.gitignore
          p.gleam
          p.go
          p.hcl
          p.heex
          p.html
          p.hyprlang
          p.javascript
          p.json
          p.lua
          p.markdown_inline
          p.mermaid
          p.nix
          p.sql
          p.typescript
          p.yaml
          p.zig
        ]))
        nvim-web-devicons
        plenary-nvim
        render-markdown-nvim
        tcomment_vim
        telescope-nvim
        telescope-fzf-native-nvim
        vim-fugitive
        vim-repeat
        vim-surround
        vim-test
        vim-tmux-navigator
        vimux
      ];
      extraPackages = with pkgs; [
        bash-language-server
        dockerfile-language-server
        expert.packages.${pkgs.stdenv.hostPlatform.system}.default
        beamMinimal28Packages.rebar3
        gopls
        gleam
        hyprls
        lua-language-server
        marksman
        nil
        nixfmt
        pyright
        rust-analyzer
        tailwindcss-language-server
        taplo
        terraform-ls
        typescript-language-server
        vscode-langservers-extracted
        yaml-language-server
        zls
      ];
    };
    mcp = {
      enable = true;
      servers = {
        tidewave = {
          url = "http://localhost:4000/tidewave/mcp";
          custom_instructions = {
            text = ''
              This is a Phoenix application, which uses Tailwind.
              Prefer using LiveView instead of regular Controllers.
              Once you are done with changes, run `mix compile` and fix any issues.
              Write tests for your changes and run `mix test` afterwards.
            '';
          };
        };
        linear = {
          url = "https://mcp.linear.app/mcp";
          headers = {
            Authorization = "Bearer {env:LINEAR_API_KEY}";
          };
        };
        appsignal = {
          url = "https://appsignal.com/api/mcp";
        };
      };
    };
    claude-code = {
      enable = true;
      enableMcpIntegration = true;
    };
    opencode = {
      enable = true;
      enableMcpIntegration = true;
      cli = {
        theme = {
          name = "rosepine";
        };
      };
      settings = {
        compaction = {
          auto = false;
          keep = {
            tokens = 15000;
          };
          buffer = "15%";
        };
        providers = {
          # Start the local endpoint with systemctl --user start llama-cpp.
          "llama.cpp" = {
            package = "@opencode/ai/providers/openai-compatible";
            name = "llama.cpp (local)";
            settings = {
              baseURL = "http://${llamaCpp.host}:${toString llamaCpp.port}/v1";
            };
            models = {
              ${llamaCpp.alias} = {
                name = "Qwen4 35B-A3B UD-IQ4_XS (local)";
                capabilities = {
                  tools = true;
                  input = [ "text" ];
                  output = [ "text" ];
                };
                limit = {
                  context = llamaCpp.contextSize;
                  output = 8192;
                };
              };
            };
          };
        };
      };
    };
    hyprlock = {
      enable = true;
    };
    zathura = {
      enable = true;
      options = {
        # source: https://github.com/edunfelt/zathura/blob/main/rose-pine
        default-bg = "#191724";
        default-fg = "#e0def4";
        statusbar-fg = "#e0def4";
        statusbar-bg = "#555169";
        inputbar-bg = "#6e6a86";
        inputbar-fg = "#ebbcba";
        notification-bg = "#e0def4";
        notification-fg = "#555169";
        notification-error-bg = "#f6c177";
        notification-error-fg = "#555169";
        notification-warning-bg = "#ebbcba";
        notification-warning-fg = "#555169";
        highlight-color = "rgba(0xeb, 0xbc, 0xba, 0.5)";
        highlight-active-color = "rgba(0xeb, 0x6f, 0x92, 0.5)";
        completion-bg = "#6e6a86";
        completion-fg = "#ebbcba";
        completion-highlight-fg = "#26233a";
        completion-highlight-bg = "#ebbcba";
        recolor-lightcolor = "#191724";
        recolor-darkcolor = "#e0def4";
        recolor = "false";
        recolor-keephue = "false";
      };
    };
  };

  wayland = {
    windowManager = {
      hyprland = {
        enable = true;
        configType = "lua";
        package = hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland;
        systemd = {
          enable = false;
        };
      };
    };
  };

  home.activation.hyprLuarc = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run install -Dm644 /dev/stdin /home/me/.config/home-manager/users/me/hypr/.luarc.json <<EOF
    ${builtins.toJSON {
      workspace.library = [
        "${config.wayland.windowManager.hyprland.finalPackage}/share/hypr/stubs"
      ];
      diagnostics.globals = [ "hl" ];
    }}
    EOF
  '';

  xdg = {
    userDirs = {
      enable = true;
      desktop = "${config.home.homeDirectory}/desktop";
      documents = "${config.home.homeDirectory}/documents";
      download = "${config.home.homeDirectory}/downloads";
      music = "${config.home.homeDirectory}/music";
      pictures = "${config.home.homeDirectory}/pictures";
      publicShare = "${config.home.homeDirectory}/public";
      templates = "${config.home.homeDirectory}/templates";
      videos = "${config.home.homeDirectory}/videos";
      setSessionVariables = true;
    };
    configFile = {
      hypr.source = liveDir "hypr";
      my-nvim.source = liveDir "nvim";
      nwg-drawer.source = liveDir "nwg-drawer";
      uwsm.source = liveDir "uwsm";
      "hypr/.luarc.json".enable = lib.mkForce false;
    };
    dataFile = {
      "icons/RoséPine".source = "${rose-pine-icons}/icons/RoséPine";
    };
  };

  fonts = {
    fontconfig = {
      enable = true;
    };
  };

  systemd = {
    user = {
      services = {
        # iio-hyprland exits when iio-sensor-proxy restarts (e.g. when the
        # sensor is rebound after resume), so let systemd bring it back.
        iio-hyprland = {
          Unit = {
            Description = "Rotate the built-in display from the accelerometer";
            After = [ "graphical-session.target" ];
            PartOf = [ "graphical-session.target" ];
          };
          Service = {
            ExecStart = lib.getExe pkgs.iio-hyprland;
            Restart = "always";
            RestartSec = 2;
          };
          Install = {
            WantedBy = [ "graphical-session.target" ];
          };
        };

        llama-cpp =
          let
            settings = {
              inherit (llamaCpp) host port alias;
              # Fetched on first start into ~/.cache/llama-cpp: 19.1 GiB core weights
              # plus a 10.7 GiB n-gram embedding ("engram") table in the second split.
              hf-repo = "unsloth/Qwen4-35B-A3B-GGUF:UD-IQ4_XS";
              # Keep the engram table in system RAM (mmapped), not in the GTT budget.
              override-tensor = "per_layer_token_embd=CPU";
              # Every quant includes Qwen4's MTP head; use it to draft tokens.
              spec-type = "draft-mtp";
              device = "Vulkan0"; # RADV, not llvmpipe
              n-gpu-layers = 999;
              flash-attn = "on";
              jinja = true;
              # Text only: avoid auto-loading the repo's vision projector.
              no-mmproj = true;
              ctx-size = llamaCpp.contextSize;
              cache-type-k = "q8_0";
              cache-type-v = "q8_0";
              # Fail loudly instead of silently offloading layers / shrinking ctx.
              fit = "off";
              # Cap thinking per response for interactive latency, not per session.
              reasoning = "on";
              reasoning-budget = 4096;
              parallel = 1;
              # Reuse the active slot's prefix without retaining extra host-RAM copies.
              cache-prompt = true;
              cache-ram = 0;
              # Bound linear-attention state snapshots; fewer may require more prefill.
              ctx-checkpoints = 4;
              # Qwen4 recommended thinking-mode sampling.
              temp = 1.0;
              top-p = 0.95;
              top-k = 20;
              min-p = 0.0;
            };
          in
          {
            Unit = {
              Description = "llama.cpp HTTP server";
            };
            # No WantedBy: start explicitly when needed and stop to release model memory.
            Service = {
              ExecStart = lib.escapeShellArgs (
                [
                  # Vulkan (RADV) uses the GTT heap natively; the HIP path on gfx1151 only
                  # sees the BIOS carve-out (512 MiB) unless GGML_CUDA_ENABLE_UNIFIED_MEMORY=1.
                  (lib.getExe' pkgs.llama-cpp-vulkan "llama-server")
                ]
                ++ lib.cli.toCommandLine (name: {
                  option = "--${name}";
                  sep = null;
                  explicitBool = false;
                }) settings
              );
              Environment = [
                "AMD_VULKAN_ICD=RADV"
                "LLAMA_CACHE=${config.xdg.cacheHome}/llama-cpp"
                # Keep Mesa's shader cache with the model cache.
                "XDG_CACHE_HOME=${config.xdg.cacheHome}/llama-cpp"
              ];
              CacheDirectory = "llama-cpp";
              Restart = "on-failure";
              RestartSec = 5;
            };
          };

        comfyui = {
          Unit = {
            Description = "ComfyUI";
          };
          # No WantedBy: start explicitly when needed and stop to release model memory.
          Service = {
            ExecStart = lib.escapeShellArgs [
              (lib.getExe pkgs.comfyui)
              "--listen=0.0.0.0"
              "--port=8188"
              # The legacy Manager UI includes its server-side Model Manager panel.
              "--enable-manager-legacy-ui"
              "--preview-method=auto"
              "--disable-partner-nodes"
              # gfx1151 / PyTorch 2.15 / ROCm 7.2: FP32 SDPA fails with
              # hipErrorNotSupported in Qwen3 prompt encoding. This selects basic
              # attention for small inputs and split attention for diffusion, on GPU.
              "--use-split-cross-attention"
              # Store Qwen3 weights in FP8 (~3.75 GiB); compute uses manual casting.
              "--fp8_e4m3fn-text-enc"
              # Soft cache headroom for the desktop and shared CPU/GPU memory.
              "--cache-ram"
              "6"
              "8"
            ];
            Environment = [
              "HIP_VISIBLE_DEVICES=0"
              # The nixpkgs patch defaults all persistent data to XDG_DATA_HOME/comfyui.
              "XDG_DATA_HOME=${config.xdg.dataHome}"
              "XDG_CACHE_HOME=${config.xdg.cacheHome}/comfyui"
              "PATH=${
                lib.makeBinPath [
                  pkgs.git
                  pkgs.coreutils
                ]
              }"
            ];
            CacheDirectory = "comfyui";
            Restart = "always";
            RestartSec = 5;
          };
        };
      };
    };
  };

  services = {
    gpg-agent = {
      enable = true;
      enableSshSupport = true;
      pinentry = {
        # A window on the desktop: prompts raised by programs without their own
        # terminal stay answerable. Falls back to curses when no display is set.
        package = pkgs.pinentry-qt;
      };
    };
    hyprpaper = {
      enable = true;
    };
    hypridle = {
      enable = true;
    };
    hyprpolkitagent = {
      enable = true;
    };
    hyprlauncher = {
      enable = true;
    };
    swaync = {
      enable = true;
    };
  };
}
