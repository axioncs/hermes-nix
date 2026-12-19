{ llm-agents }:
{ config, lib, pkgs, ... }:

let
  inherit (lib) mkOption mkEnableOption mkIf mkMerge types optional optionals optionalAttrs;
  cfg = config.programs.hermes-agent;
  upstream = llm-agents.packages.${pkgs.stdenv.hostPlatform.system};

  home = config.users.users.${cfg.user}.home;
  hermesHome = if cfg.hermesHome != null then cfg.hermesHome else "${home}/.hermes";

  cuaDriver = pkgs.callPackage ./cua-driver.nix { };

  screenPackages = with pkgs; [
    tigervnc
    xfwm4
    xfce4-panel
    xfdesktop
    xfce4-settings
    xfce4-terminal
    dbus
    xauth
    xdpyinfo
    xsetroot
    xprop
    setxkbmap
    xset
    dejavu_fonts
  ];

  defaultSettings = optionalAttrs cfg.defaults.enable {
    checkpoints.enabled = true;
    auxiliary = {
      free_only = true;
      openrouter_model = "nvidia/nemotron-3-ultra-550b-a55b:free";
      vision = {
        provider = "openrouter";
        model = "nvidia/nemotron-3.5-super-vl:free";
      };
    };
    stt = {
      enabled = true;
      provider = "local";
    };
    voice.gpt_live.auth = "api_key";
    platform_toolsets = {
      cli = [
        "browser"
        "clarify"
        "code_execution"
        "computer_use"
        "connections"
        "context_engine"
        "cronjob"
        "delegation"
        "desktop_ui"
        "file"
        "image_gen"
        "kanban"
        "memory"
        "project"
        "session_search"
        "skills"
        "terminal"
        "todo"
        "tts"
        "video"
        "video_gen"
        "vision"
        "web"
      ];
      telegram = [
        "browser"
        "clarify"
        "code_execution"
        "computer_use"
        "connections"
        "context_engine"
        "cronjob"
        "delegation"
        "desktop_ui"
        "file"
        "image_gen"
        "kanban"
        "memory"
        "project"
        "session_search"
        "skills"
        "terminal"
        "todo"
        "tts"
        "video"
        "video_gen"
        "vision"
        "web"
      ];
    };
    agent.disabled_toolsets = [
      "a2a"
      "bot_room"
      "discord"
      "discord_admin"
      "feishu_doc"
      "feishu_drive"
      "homeassistant"
      "setup"
      "x_search"
      "yuanbao"
    ];
  };

  allExtraPackages =
    cfg.extraPackages
    ++ optionals cfg.computerUse.enable [ cuaDriver ]
    ++ optionals cfg.screen.enable screenPackages
    ++ optionals cfg.lsp.enable cfg.lsp.servers
    ++ optionals cfg.sandbox.enable [ pkgs.bubblewrap ];

  pmUnwrapped = upstream.hermes-agent.unwrapped.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace pm/nix_admission.py \
        --replace-fail '    path = stamp.get("pythonPath")' '    import sysconfig as _sysconfig; path = [str(Path(__file__).resolve().parent.parent), _sysconfig.get_paths()["purelib"]]'
    '';
  });

  package =
    let
      overrides =
        (lib.optionalAttrs (cfg.extras != null) { extras = cfg.extras; })
        // lib.optionalAttrs cfg.pm.enable { hermes-agent-unwrapped = pmUnwrapped; };
    in
    (if overrides == { } then cfg.package else cfg.package.override overrides).withPythonPackages (
      ps: cfg.extraPythonPackages ps ++ optionals cfg.browser.playwright [ ps.playwright ]
    );

  chromiumExe = "/run/current-system/sw/bin/${cfg.browser.package.meta.mainProgram}";

  settings = lib.recursiveUpdate
    (
      lib.recursiveUpdate
        (lib.optionalAttrs cfg.browser.enable { browser.executable_path = chromiumExe; })
        defaultSettings
    )
    cfg.settings;

  settingsJson = pkgs.writeText "hermes-settings.json" (builtins.toJSON settings);

  mergeScript = pkgs.writeScript "hermes-config-merge" ''
    #!${pkgs.python3.withPackages (ps: [ ps.ruamel-yaml ])}/bin/python3
    import json, sys
    from pathlib import Path
    from ruamel.yaml import YAML
    from ruamel.yaml.scalarstring import SingleQuotedScalarString as Q

    yaml = YAML()
    new = json.load(open(sys.argv[1]))
    path = Path(sys.argv[2])
    path.parent.mkdir(parents=True, exist_ok=True)
    old = (yaml.load(path) if path.exists() else None) or {}

    def quote(v):
        if isinstance(v, dict):
            return {k: quote(x) for k, x in v.items()}
        if isinstance(v, list):
            return [quote(x) for x in v]
        return Q(v) if isinstance(v, str) else v

    def merge(a, b):
        for k, v in b.items():
            if isinstance(a.get(k), dict) and isinstance(v, dict):
                merge(a[k], v)
            else:
                a[k] = quote(v)

    merge(old, new)
    yaml.dump(old, path)
  '';

  playwrightEnv = lib.optionalAttrs (cfg.browser.enable && cfg.browser.playwright) {
    PLAYWRIGHT_BROWSERS_PATH = "${pkgs.playwright-driver.browsers}";
    PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS = "true";
  };

  cuaEnv = lib.optionalAttrs cfg.computerUse.enable {
    HERMES_CUA_DRIVER_CMD = "${cuaDriver}/bin/cua-driver";
  };

  servicePath = [ package pkgs.bash pkgs.git ]
    ++ allExtraPackages
    ++ [
      hermesHome
      "${home}/.local"
      "/run/wrappers"
      "/etc/profiles/per-user/${cfg.user}"
      "/run/current-system/sw"
    ];
in
{
  options.programs.hermes-agent = {
    enable = mkEnableOption "Hermes Agent";

    user = mkOption {
      type = types.str;
      description = "Account that owns ~/.hermes and runs the gateway.";
    };

    hermesHome = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Override HERMES_HOME (default: ~user/.hermes).";
    };

    package = mkOption {
      type = types.package;
      default = upstream.hermes-agent;
      defaultText = lib.literalExpression "llm-agents.packages.\${system}.hermes-agent";
      description = "Base Hermes package.";
    };

    extras = mkOption {
      type = types.nullOr (types.listOf types.str);
      default = null;
      example = [ "anthropic" "acp" "mcp" "messaging" ];
      description = "Python extras to build in. null = llm-agents' default set.";
    };

    extraPythonPackages = mkOption {
      type = types.functionTo (types.listOf types.package);
      default = _: [ ];
      example = lib.literalExpression "ps: [ ps.hindsight-client ]";
      description = "Python packages for plugins.";
    };

    extraPackages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Extra tools, installed system-wide and put on the gateway's PATH.";
    };

    settings = mkOption {
      type = types.attrsOf types.anything;
      default = { };
      example = { model.default = "anthropic/claude-sonnet-4"; };
      description = "Deep-merged into config.yaml on login and switch. Other keys are left alone.";
    };

    browser = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Install Chromium and set browser.executable_path.";
      };
      package = mkOption {
        type = types.package;
        default = pkgs.chromium;
        defaultText = lib.literalExpression "pkgs.chromium";
        description = "Chromium used by the browser tools.";
      };
      playwright = mkOption {
        type = types.bool;
        default = true;
        description = "Export PLAYWRIGHT_BROWSERS_PATH and install the Playwright Python package.";
      };
    };

    computerUse = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Install cua-driver and set HERMES_CUA_DRIVER_CMD.";
      };
    };

    screen = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Install the Agent Screen runtime (Xvnc + Xfce core + X tools).";
      };
    };

    lsp = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Put language servers on PATH for Hermes LSP diagnostics.";
      };
      servers = mkOption {
        type = types.listOf types.package;
        default = with pkgs; [
          rust-analyzer
          ty
          pyright
          yaml-language-server
          bash-language-server
          shellcheck
        ];
        description = "Language server packages resolved by Hermes via PATH.";
      };
    };

    sandbox = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Install bubblewrap for the bubblewrap terminal sandbox plugin.";
      };
    };

    pm = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Patch the install stamp so hermes pm and plugin installs work under Nix.";
      };
    };

    defaults = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Apply Hermes defaults (checkpoints, free-only auxiliary, local STT, toolset list); user settings override.";
      };
    };

    gateway = {
      enable = mkEnableOption "the messaging gateway as a systemd user service";
      replace = mkOption {
        type = types.bool;
        default = true;
        description = "Pass --replace so the unit takes ownership from a manual/on-demand gateway.";
      };
      environmentFiles = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Optional KEY=VALUE files for the gateway unit.";
      };
    };

    desktop.enable = mkEnableOption "the Hermes Desktop app";
  };

  config = mkIf cfg.enable (mkMerge [
    {
      environment.systemPackages = [ package ]
        ++ lib.optional cfg.desktop.enable (upstream.hermes-desktop.override { hermes-agent = package; })
        ++ lib.optional cfg.browser.enable cfg.browser.package
        ++ allExtraPackages;

      environment.variables = playwrightEnv
        // cuaEnv
        // lib.optionalAttrs (cfg.hermesHome != null) { HERMES_HOME = cfg.hermesHome; };

      system.userActivationScripts.hermes-config.text = ''
        if [ "$(${pkgs.coreutils}/bin/id -un)" = ${lib.escapeShellArg cfg.user} ]; then
          ${mergeScript} ${settingsJson} ${lib.escapeShellArg "${hermesHome}/config.yaml"}
        fi
      '';
    }

    (mkIf cfg.gateway.enable {
      users.users.${cfg.user}.linger = true;

      systemd.user.services.hermes-gateway = {
        description = "Hermes Agent Gateway";
        wantedBy = [ "default.target" ];
        after = [ "nixos-activation.service" ];
        path = servicePath;
        unitConfig = {
          ConditionUser = cfg.user;
          StartLimitIntervalSec = 300;
          StartLimitBurst = 5;
        };
        environment = {
          HERMES_HOME = hermesHome;
          HERMES_SUPERVISED_CHILD = "1";
        } // playwrightEnv // cuaEnv;
        serviceConfig = {
          Type = "simple";
          ExecStart = "${package}/bin/hermes gateway run${lib.optionalString cfg.gateway.replace " --replace"}";
          ExecReload = "${pkgs.coreutils}/bin/kill -USR1 $MAINPID";
          WorkingDirectory = "-${hermesHome}";
          EnvironmentFile = map (f: "-" + f) cfg.gateway.environmentFiles;
          Restart = "always";
          RestartSec = 5;
          RestartForceExitStatus = 75;
          SuccessExitStatus = 75;
          RestartPreventExitStatus = 78;
          KillMode = "mixed";
          TimeoutStopSec = 70;
        };
      };
    })
  ]);
}
