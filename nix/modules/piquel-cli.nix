{ ... }:
let
  module =
    {
      hosts,
      pkgs,
      lib,
      ...
    }:
    let
      managed = lib.filterAttrs (_: host: host.ssh.enable or false) hosts;
      machines =
        lib.mapAttrsToList (name: host: {
          inherit name;
          inherit (host) username;
          address = name;
          aliases = host.ssh.aliases or [ ];
          ssh = removeAttrs host.ssh [
            "enable"
            "aliases"
          ];
        }) managed
        ++ import ../machines.nix;

      sshConfig =
        machine:
        let
          aliases = machine.aliases or [ ];
          names = lib.unique (
            [
              machine.name
              machine.address
            ]
            ++ aliases
            ++ (machine.extraAddresses or [ ])
            ++ (machine.ssh.sourceAddresses or [ ])
          );
        in
        ''
          Host ${lib.concatStringsSep " " names}
            User ${machine.username}
            IdentityAgent ~/.ssh/piquel/agent
            CertificateFile ~/.ssh/piquel/session-cert.pub
            ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin "IdentityFile ~/.ssh/id_ed25519_sk"}
        ''
        + lib.optionalString (aliases != [ ]) ''
          Host ${lib.concatStringsSep " " aliases}
            HostName ${machine.address}
        '';
    in
    {
      imports = [ ./_piquel-cli-options.nix ];
      programs.piquelcli = {
        enable = true;
        settings = {
          ssh = {
            principal = "piquel";
            authority = builtins.readFile ../yubikey.pub;
            lifetime = "8h";
          };
          machines = map (
            machine:
            removeAttrs machine [
              "aliases"
              "extraAddresses"
            ]
          ) machines;
          inherit (import ../projects.nix) sessions projects;
        };
      };

      programs.ssh.extraConfig = lib.concatMapStrings sshConfig machines + "Host *\n";
    };
in
{
  flake.darwinModules.piquel-cli = module;
  flake.nixosModules.piquel-cli = module;
}
