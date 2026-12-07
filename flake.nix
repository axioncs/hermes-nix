{
  description = "One NixOS module that installs Hermes Agent (from numtide/llm-agents.nix) with browser, gateway and desktop wired up";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    llm-agents.url = "github:numtide/llm-agents.nix";
  };

  nixConfig = {
    extra-substituters = [ "https://cache.numtide.com" ];
    extra-trusted-public-keys = [ "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=" ];
  };

  outputs =
    { self, nixpkgs, llm-agents, ... }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f system nixpkgs.legacyPackages.${system});
    in
    {
      nixosModules.default = import ./nix/module.nix { inherit llm-agents; };

      packages = forAll (system: _: {
        default = llm-agents.packages.${system}.hermes-agent;
        desktop = llm-agents.packages.${system}.hermes-desktop;
      });

      formatter = forAll (_: pkgs: pkgs.alejandra);

      checks = forAll (system: pkgs: {
        module-eval =
          let
            eval = nixpkgs.lib.nixosSystem {
              inherit system;
              modules = [
                self.nixosModules.default
                {
                  boot.loader.grub.enable = false;
                  fileSystems."/" = { device = "none"; fsType = "tmpfs"; };
                  users.users.alice.isNormalUser = true;
                  programs.hermes-agent = {
                    enable = true;
                    user = "alice";
                    gateway.enable = true;
                    desktop.enable = true;
                    extras = [ "anthropic" "acp" "mcp" "messaging" ];
                    settings.model.default = "anthropic/claude-sonnet-4";
                  };
                  system.stateVersion = "26.05";
                }
              ];
            };
          in
          pkgs.writeText "hermes-module-eval"
            (builtins.unsafeDiscardStringContext eval.config.system.build.toplevel.drvPath);
      });
    };
}
