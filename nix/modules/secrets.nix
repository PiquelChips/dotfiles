{ inputs, ... }:
{
  perSystem =
    { inputs', pkgs, ... }:
    {
      devShells.secrets = pkgs.mkShellNoCC {
        packages = [
          pkgs.age
          inputs'.agenix.packages.default
        ];
      };
    };

  flake.nixosModules.secrets =
    { options, pkgs, ... }:
    let
      dir = ../../secrets;
    in
    {
      imports = [
        inputs.agenix.nixosModules.default
      ];

      environment.systemPackages = [
        inputs.agenix.packages.${pkgs.stdenv.hostPlatform.system}.default
      ];

      age.identityPaths = options.age.identityPaths.default ++ [ "/var/lib/agenix/key.txt" ];

      age.secrets = {
        psswd.file = dir + /psswd.age;
        wifi-env = {
          file = dir + /wifi-env.age;
          mode = "0400";
        };
        piqueld-discord-webhook.file = dir + /piqueld-discord-webhook.age;
      };
    };
}
