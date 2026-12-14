{ ... }:
let
  cargoConfig = ../../dotfiles/cargo/config.toml;

  # Links the global Cargo config into a user's home. ~/.cargo itself stays
  # writable, since Cargo keeps its registry, git checkouts & binaries there.
  linkScript =
    {
      home,
      user,
      group,
    }:
    ''
      install -d -o ${user} -g ${group} ${home}/.cargo
      ln -sfn /etc/dotfiles-cargo/config.toml ${home}/.cargo/config.toml
      chown -h ${user}:${group} ${home}/.cargo/config.toml
    '';
in
{
  flake.nixosModules.cargo =
    { lib, pkgs, ... }:
    {
      environment.etc."dotfiles-cargo/config.toml".source = cargoConfig;

      systemd.user.services.worktree-builds = {
        description = "Remove idle Cargo output in temporary and settled worktrees";
        unitConfig = {
          ConditionUser = "piquel";
          ConditionPathExists = "%h/.t3/userdata/statev2.sqlite";
        };
        path = [ pkgs.git ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.python3}/bin/python3 -I ${../../dotfiles/cargo/worktree-builds.py} --apply";
          Nice = 15;
          IOSchedulingClass = "idle";
        };
      };

      systemd.user.timers.worktree-builds = {
        description = "Check for abandoned worktree builds daily";
        unitConfig.ConditionUser = "piquel";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "daily";
          Persistent = true;
          RandomizedDelaySec = "15min";
        };
      };

      system.activationScripts.cargo =
        lib.stringAfter
          [
            "users"
            "etc"
          ]
          (linkScript {
            home = "/home/piquel";
            user = "piquel";
            group = "users";
          });
    };

  flake.darwinModules.cargo =
    { ... }:
    {
      environment.etc."dotfiles-cargo/config.toml".source = cargoConfig;

      system.activationScripts.postActivation.text = linkScript {
        home = "/Users/ronan";
        user = "ronan";
        group = "staff";
      };
    };
}
