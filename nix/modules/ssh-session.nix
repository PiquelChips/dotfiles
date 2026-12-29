{ ... }:
let
  builderAddresses = [
    "100.123.77.68"
    "fd7a:115c:a1e0::c538:4d44"
  ];
  module =
    { pkgs, lib, ... }:
    let
      python = pkgs.python3.withPackages (ps: [ ps.cryptography ]);
      session = pkgs.replaceVars ./ssh-session.py {
        builderAddresses = lib.concatStringsSep "," builderAddresses;
      };
      sshCommand =
        action:
        pkgs.writeShellScriptBin "ssh-${action}" ''
          export PATH=${lib.makeBinPath [ pkgs.openssh ]}:$PATH
          exec ${python}/bin/python3 -I ${session} ${action} "$@"
        '';
    in
    {
      environment.systemPackages = map sshCommand [
        "unlock"
        "lock"
        "status"
      ];

      programs.ssh.extraConfig = ''
        Host ovh-1 nixosbtw nixobtw piquel-pi pi 100.88.40.104 100.96.91.58 ${lib.concatStringsSep " " builderAddresses}
          User piquel
          IdentityAgent ~/.ssh/piquel/agent
          CertificateFile ~/.ssh/piquel/session-cert.pub
          ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin "IdentityFile ~/.ssh/id_ed25519_sk"}
        Host nixobtw
          HostName nixosbtw
        Host pi
          HostName piquel-pi
        Host *
      '';
    };
in
{
  flake.darwinModules.ssh-session = module;
  flake.nixosModules.ssh-session = module;
}
