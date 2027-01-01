{ inputs, ... }:
{
  # Lets all checkouts share Cargo builds, mostly in memory, instead of each
  # writing its own to the SSD. Takes the place of rustup's `cargo`, which
  # still provides the compilers.
  flake.nixosModules.cargo-coordinator =
    {
      lib,
      pkgs,
      username,
      ...
    }:
    let
      fork = inputs.cargo.packages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      users.users.${username}.packages = [ (lib.hiPrio fork.default) ];

      systemd.user.services.cargo-coordinator = {
        description = "Shared local Cargo builds";
        unitConfig.ConditionUser = username;
        wantedBy = [ "default.target" ];
        serviceConfig = {
          ExecStart = "${fork.cargo}/bin/cargo coordinator";
          Restart = "on-failure";
          OOMScoreAdjust = -100;
        };
      };
    };
}
