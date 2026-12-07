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
| `browser.playwright` | `true` | `PLAYWRIGHT_BROWSERS_PATH` |
| `gateway.environmentFiles` | `[ ]` | Optional env files; `~/.hermes/.env` is read anyway |

## Updating

`nix flake update llm-agents`, then rebuild. A GitHub Action updates and commits `flake.lock` every 6 hours if the check passes.
After an update: `systemctl --user restart hermes-gateway`.

## Notes

* Manage the gateway with `systemctl --user`. Do not run `hermes gateway install`:
  its unit in `~/.config/systemd/user` would shadow this one.
* `hermes doctor` warns "Node.js not found" because it only counts its own Node.
* Do not force `llm-agents` to follow your nixpkgs, or the binary cache misses.
