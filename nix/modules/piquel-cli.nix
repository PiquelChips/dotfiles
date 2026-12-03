{ inputs, ... }:
let
  settings = {
    projects_dir = "~/Projects";
    default_session = "default";

    machines = [
      {
        name = "nixosbtw";
        address = "nixosbtw";
        username = "piquel";
      }
      {
        name = "pi";
        address = "piquel-pi";
        username = "piquel";
      }
      {
        name = "ovh-1";
        # Its tailnet address: its SSH isn't public.
        address = "100.88.40.104";
        username = "piquel";
      }
    ];

    sessions = {
      default = {
        windows = [
          { commands = [ "vim ." ]; }
          { commands = [ "git pull" ]; }
        ];
      };
      just = {
        windows = [
          { commands = [ "vim ." ]; }
          {
            commands = [
              "git pull"
              "just"
            ];
          }
        ];
      };
      rust = {
        windows = [
          { commands = [ "vim ." ]; }
          {
            commands = [
              "git pull"
              "cargo clippy"
            ];
          }
        ];
      };
    };

    projects = [
      {
        repository = "git@github.com:PiquelChips/dotfiles.git";
        path = "~/dotfiles";
        default_session = {
          windows = [
            { commands = [ "vim ." ]; }
            {
              commands = [
                "git pull"
                "nix flake update"
                "sudo nixos-rebuild switch --flake .#piquel"
              ];
            }
            { commands = [ "btop" ]; }
          ];
        };
      }
      {
        repository = "git@github.com:sourceorigin-dev/infra";
        default_session = {
          windows = [
            { commands = [ "vim ." ]; }
            {
              commands = [
                "git pull"
                "nix flake update"
              ];
            }
            { commands = [ "ssh piquel@remote.piquel.fr" ]; }
          ];
        };
      }
      {
        repository = "git@github.com:sourceorigin-dev/vps-setup";
        default_session = {
          windows = [
            { commands = [ "vim ." ]; }
            {
              commands = [
                "git pull"
                "docker --context default compose up -d"
              ];
            }
            { commands = [ "ssh piquel@piquel.fr" ]; }
          ];
        };
      }
      {
        repository = "git@github.com:sourceorigin-dev/sourceorigin";
        default_session = {
          windows = [
            { commands = [ "vim ." ]; }
            {
              commands = [
                "git pull"
                "just lint"
              ];
            }
          ];
        };

      }
      {
        repository = "git@github.com:PiquelChips/bartenheim.git";
        default_session = {
          windows = [
            { commands = [ "vim ." ]; }
            { commands = [ "git pull" ]; }
            {
              commands = [
                "pnpm install"
                "pnpm run dev"
              ];
            }
          ];
        };
      }
      {
        repository = "git@github.com:sourceorigin-dev/piqueld.git";
        name = "piqueld";
        path = "~/Projects/piqueld";
        default_session = {
          windows = [
            { commands = [ "vim ." ]; }
            {
              commands = [
                "git pull"
                "just"
              ];
            }
          ];
        };
      }
      {
        repository = "git@github.com:sourceorigin-dev/origin.git";
        default_session = {
          windows = [
            { commands = [ "vim ." ]; }
            {
              commands = [
                "git pull"
                "just"
              ];
            }
          ];
        };
      }
      {
        repository = "git@github.com:PiquelChips/piquel-cli.git";
        default_session = "rust";
      }
      {
        repository = "git@github.com:sourceorigin-dev/piquel-log.git";
        default_session = "rust";
      }
      {
        repository = "git@github.com:HypixelStudios/hytale-shared-source.git";
        name = "hytale";
        path = "~/Projects/Hytale";
        default_session = {
          windows = [
            { commands = [ "vim ." ]; }
            {
              commands = [
                "git pull"
              ];
            }
          ];
        };
      }
      {
        repository = "git@github.com:bevyengine/bevy.git";
        default_session = "rust";
      }
      {
        repository = "git@github.com:DirkEngine/DirkEngine.git";
        name = "dirkengine";
        path = "~/Projects/DirkEngine";
        default_session = "just";
      }
      {
        repository = "git@github.com:PiquelChips/Homework.git";
        name = "homework";
        path = "~/homework";
        default_session = "default";
      }
      {
        repository = "git@github.com:pingdotgg/t3code";
        default_session = {
          windows = [
            { commands = [ "vim ." ]; }
            {
              commands = [
                "git pull"
                "pnpm run dist:desktop:linux"
                "pnpm run start:desktop"
              ];
            }
          ];
        };
      }
    ];
  };
in
{
  flake.nixosModules.piquel-cli =
    { ... }:
    {
      imports = [
        inputs.piquel-cli.nixosModules.default
      ];

      programs.piquelcli = {
        enable = true;
        inherit settings;
      };
    };

  flake.darwinModules.piquel-cli =
    { ... }:
    {
      imports = [
        inputs.piquel-cli.nixosModules.default
      ];

      programs.piquelcli = {
        enable = true;
        inherit settings;
      };
    };
}
