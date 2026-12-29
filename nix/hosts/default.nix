{
  inputs,
  self,
  lib,
  ...
}:
let
  hosts = {
    nixosbtw = {
      system = "x86_64-linux";
      username = "piquel";
      module = ./nixosbtw;
      ssh = {
        enable = true;
        aliases = [ "nixobtw" ];
        remoteUnlock = true;
        sourceAddresses = [
          "100.123.77.68"
          "fd7a:115c:a1e0::c538:4d44"
        ];
      };
    };
    piquel-darwin = {
      system = "aarch64-darwin";
      username = "ronan";
      module = ./piquel-darwin;
    };
  };

  configurations =
    platform: constructor: modules:
    lib.mapAttrs (
      name: host:
      constructor {
        specialArgs = {
          inherit inputs self hosts;
          inherit (host) username;
        };
        modules =
          (with modules; [
            agent-tools
            binary-caches
            nvim
            zsh
            tmux
            piquel-cli
            piqueld
            sccache
            cargo
          ])
          ++ [
            (./. + "/${platform}")
            host.module
            {
              networking.hostName = name;
              nixpkgs.hostPlatform = host.system;
            }
          ];
      }
    ) (lib.filterAttrs (_: host: lib.hasSuffix "-${platform}" host.system) hosts);
in
{
  flake = {
    hosts = lib.mapAttrs (_: host: { inherit (host) system username; }) hosts;
    nixosConfigurations = configurations "linux" inputs.nixpkgs.lib.nixosSystem self.nixosModules;
    darwinConfigurations =
      configurations "darwin" inputs.nix-darwin.lib.darwinSystem
        self.darwinModules;
  };

  perSystem = { system, ... }: {
    packages = lib.optionalAttrs (lib.hasSuffix "-darwin" system) {
      inherit (inputs.nix-darwin.packages.${system}) darwin-rebuild;
    };
  };
}
