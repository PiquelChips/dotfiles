{
  config,
  self,
  lib,
  username,
  ...
}:
let
  yubikey = lib.removeSuffix "\n" (builtins.readFile ../../yubikey.pub);
in
{
  imports = [
    ./hardware-configuration.nix
    self.nixosModules.build-machine
    self.nixosModules.cargo-coordinator
    self.nixosModules.secrets
  ];

  system.stateVersion = "25.11";

  users.users.${username} = {
    hashedPasswordFile = config.age.secrets.psswd.path;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHVqRluVYJXXoNYyFQzkZm2v2bRnAv/PNuoLRr2G2/Dv piquel@piquel.fr"
      yubikey
      ''cert-authority,principals="${username}" ${yubikey}''
    ];
  };

  networking = {
    networkmanager.ensureProfiles = {
      environmentFiles = [ config.age.secrets.wifi-env.path ];

      profiles."primary-wifi" = {
        connection = {
          id = "primary-wifi";
          type = "wifi";
          autoconnect = true;
        };

        wifi = {
          mode = "infrastructure";
          ssid = "$SSID";
        };

        wifi-security = {
          key-mgmt = "wpa-psk";
          psk = "$PSK";
        };

        ipv4.method = "auto";
        ipv6.method = "auto";
      };
    };

    interfaces."enp39s0".wakeOnLan.enable = true;
  };
}
