{ ... }:
let
  cargoConfig = ../../config/cargo/config.toml;
in
{
  flake.nixosModules.cargo =
    { pkgs, username, ... }:
    {
      environment.etc."dotfiles-cargo/config.toml".source = cargoConfig;

      systemd.user.services.worktree-builds = {
        description = "Remove idle Cargo output in temporary and settled worktrees";
        unitConfig = {
          ConditionUser = username;
          ConditionPathExists = "%h/.t3/userdata/statev2.sqlite";
        };
        path = [ pkgs.git ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.python3}/bin/python3 -I ${../../config/cargo/worktree-builds.py} --apply";
          Nice = 15;
          IOSchedulingClass = "idle";
        };
      };

      systemd.user.timers.worktree-builds = {
        description = "Check for abandoned worktree builds daily";
        unitConfig.ConditionUser = username;
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "daily";
          Persistent = true;
          RandomizedDelaySec = "15min";
        };
      };

      systemd.user.tmpfiles.users.${username}.rules = [
        "L %h/.cargo/config.toml - - - - /etc/dotfiles-cargo/config.toml"
      ];
    };

  flake.darwinModules.cargo =
    { username, ... }:
    {
      environment.etc."dotfiles-cargo/config.toml".source = cargoConfig;

      system.activationScripts.postActivation.text = ''
        install -d -o ${username} -g staff /Users/${username}/.cargo
        ln -sfn /etc/dotfiles-cargo/config.toml /Users/${username}/.cargo/config.toml
        chown -h ${username}:staff /Users/${username}/.cargo/config.toml
      '';
    };
}
