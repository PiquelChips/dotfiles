{ inputs, ... }:
{
  flake.nixosModules.secrets =
    { pkgs, ... }:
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

      age = {
        # The SSH host key opens secrets encrypted to its `ssh-ed25519`
        # recipient. The native age identity opens those encrypted to
        # post-quantum recipients: `age-keygen -pq` writes it, and it must
        # belong to root with mode 0600. agenix skips it while it is missing.
        identityPaths = [
          "/etc/ssh/ssh_host_ed25519_key"
          "/var/lib/agenix/identity.txt"
        ];

        secrets = {
          psswd.file = dir + /psswd.age;
          wifi-env = {
            file = dir + /wifi-env.age;
            mode = "0400";
          };
          piqueld-discord-webhook.file = dir + /piqueld-discord-webhook.age;
        };
      };
    };
}
