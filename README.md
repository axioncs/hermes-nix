# hermes-nix

One NixOS module for [Hermes Agent](https://github.com/NousResearch/hermes-agent),
using the packages from [numtide/llm-agents.nix](https://github.com/numtide/llm-agents.nix).

## Use

```nix
# flake.nix
inputs.hermes = {
  url = "github:axioncs/hermes-nix";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

```nix
# a NixOS module
imports = [ inputs.hermes.nixosModules.default ];

programs.hermes-agent = {
  enable = true;
  user = "alice";
  gateway.enable = true;
  desktop.enable = true;
};
```

## Options

| Option | Default | Purpose |
|---|---|---|
| `extras` | llm-agents' set | Python extras. Keep `acp` if an editor uses `hermes acp`. |
| `extraPythonPackages` | none | Plugin dependencies |
| `extraPackages` | `[ ]` | Extra tools for the system and gateway |
| `settings` | `{ }` | Merged into `config.yaml` on login and switch |
| `browser.enable` | `true` | Chromium plus `browser.executable_path` |
| `browser.playwright` | `true` | `PLAYWRIGHT_BROWSERS_PATH` plus the Playwright Python package |
| `computerUse.enable` | `true` | Prebuilt cua-driver package and `HERMES_CUA_DRIVER_CMD` |
| `screen.enable` | `true` | Agent Screen runtime: Xvnc, Xfce core, X tools, fonts |
| `lsp.enable` / `lsp.servers` | `true` / `[rust-analyzer ty pyright yaml-language-server bash-language-server shellcheck]` | LSP servers on the gateway and session PATH |
| `sandbox.enable` | `true` | bubblewrap package for the `bubblewrap` terminal plugin |
| `pm.enable` | `true` | Patch Hermes' install stamp so `hermes pm` and plugin installs work under Nix |
| `defaults.enable` | `true` | Config defaults: checkpoints, free-only auxiliary, local STT, `voice.gpt_live.auth = api_key`, toolset list |
| `gateway.replace` | `true` | `hermes gateway run --replace` so the unit takes over from an on-demand gateway |
| `gateway.environmentFiles` | `[ ]` | Optional env files; `~/.hermes/.env` is read anyway |

`defaults.enable` merges these keys (anything in `settings` overrides them):

```yaml
agent.disabled_toolsets: [a2a, bot_room, discord, discord_admin, feishu_doc, feishu_drive, homeassistant, setup, x_search, yuanbao]
auxiliary.free_only: true
checkpoints.enabled: true
stt: { enabled: true, provider: local }
voice.gpt_live.auth: api_key
```

`stt` uses the `faster-whisper` already shipped in the `voice` extra; the first transcription
downloads the model. `project`, `video`, `desktop_ui` and `context_engine` are no longer disabled.

## Bubblewrap plugin

`hermes plugins install bubblewrap` now works (PM stamp patched), and the plugin is enabled. The
terminal backend stays `local` until you opt in:

```sh
hermes config set terminal.backend bubblewrap
```

Before switching, note the sandbox policy: `$HOME` is a tmpfs with allowlisted dot entries, and
`~/.local`, `~/.local/share`, `~/.config` are default-deny. Working directories under `~/.local/share`
(ember, hermes-nix) and Hermes' own home need settings:

```sh
hermes config set plugins.entries.bubblewrap.settings.binds '[{"src": "/home/alice/.local/share/hermes-nix", "readonly": false}, {"src": "/home/alice/.local/share/ember", "readonly": false}]'
```

Without them, file tools (which also run inside the sandbox) cannot edit those paths. A gateway
running as a service may also need `bin` in `home_allow` because `~/.hermes/bin` is on its PATH.

## Updating

`nix flake update llm-agents`, then rebuild. A GitHub Action updates and commits `flake.lock` every 6 hours if the check passes.
After an update: `systemctl --user restart hermes-gateway`.

## Notes

* Manage the gateway with `systemctl --user`. Do not run `hermes gateway install`:
  its unit in `~/.config/systemd/user` would shadow this one.
* `hermes doctor` warns "Node.js not found" because it only counts its own Node.
* Do not force `llm-agents` to follow your nixpkgs, or the binary cache misses.
* cua-driver is a prebuilt Rust binary (`nix/cua-driver.nix`, release 0.52.0, autoPatchelf'd against
  libX11/libXi/libxkbcommon/libgcc).
