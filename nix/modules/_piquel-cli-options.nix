{
  config,
  lib,
  pkgs,
  self,
  ...
}:
let
  cfg = config.programs.piquelcli;
  settingsFormat = pkgs.formats.json { };
  configFile = settingsFormat.generate "piquel-cli.json" cfg.settings;
  basePiquel = self.packages.${pkgs.stdenv.hostPlatform.system}.piquel;

  wrappedPiquel = pkgs.symlinkJoin {
    name = "piquelcli-wrapped";
    paths = [ basePiquel ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/piquel \
          --set PIQUEL_CONFIG ${configFile} \
          --prefix PATH : ${
            lib.makeBinPath [
              pkgs.fzf
              pkgs.git
              pkgs.openssh
              pkgs.tmux
            ]
          }
    '';
  };
in
{
  options.programs.piquelcli = {
    enable = lib.mkEnableOption "piquelcli";

    package = lib.mkOption {
      type = lib.types.package;
      default = wrappedPiquel;
      defaultText = "The configured piquel package";
    };

    settings = lib.mkOption {
      description = "The configuration being passed to the CLI";
      type = lib.types.submodule {
        freeformType = settingsFormat.type;
        options =
          let
            inherit (lib) mkOption types;

            windowConfigType = types.submodule {
              options = {
                name = mkOption {
                  type = types.nullOr types.str;
                  default = null;
                  description = "Optional tmux window name.";
                };
                commands = mkOption {
                  type = types.listOf types.str;
                  default = [ ];
                  description = "List of commands to run in the window";
                };
              };
            };

            sessionConfigType = types.submodule {
              options = {
                windows = mkOption {
                  type = types.listOf windowConfigType;
                  default = [ ];
                  description = "Windows in this session template.";
                };
              };
            };

            projectConfigType = types.submodule {
              options = {
                repository = mkOption {
                  type = types.str;
                  description = "Git repository URL for the project.";
                };
                name = mkOption {
                  type = types.nullOr types.str;
                  default = null;
                  description = "Optional configured project name.";
                };
                path = mkOption {
                  type = types.nullOr types.str;
                  default = null;
                  description = "Optional local project path.";
                };
                default_session = mkOption {
                  type = types.nullOr (
                    types.oneOf [
                      types.str
                      sessionConfigType
                    ]
                  );
                  default = null;
                  description = "Optional default session template name or inline session config for this project.";
                };
              };
            };

            lifetimeType = types.strMatching "[1-9][0-9]*[smh]";

            machineConfigType = types.submodule {
              options = {
                name = mkOption {
                  type = types.str;
                  description = "Machine name used by piquel ssh.";
                };
                address = mkOption {
                  type = types.str;
                  description = "SSH server address for the machine.";
                };
                ssh = {
                  remoteUnlock = lib.mkEnableOption "remote SSH certificate management";
                  sourceAddresses = mkOption {
                    type = types.listOf types.str;
                    default = [ ];
                    description = "Source IPs allowed by a remote certificate. Required for remote unlock.";
                  };
                  lifetime = mkOption {
                    type = types.nullOr lifetimeType;
                    default = null;
                    description = "Optionally shorten this machine's SSH certificate lifetime.";
                  };
                };
                username = mkOption {
                  type = types.str;
                  description = "SSH username for the machine.";
                };
              };
            };
          in
          {
            ssh = mkOption {
              default = null;
              description = "Optional SSH certificate signing and verification settings.";
              type = types.nullOr (
                types.submodule {
                  options = {
                    principal = mkOption {
                      type = types.str;
                      description = "User principal trusted by the SSH servers.";
                    };
                    authority = mkOption {
                      type = types.str;
                      description = "OpenSSH public key of the signing authority.";
                    };
                    lifetime = mkOption {
                      type = lifetimeType;
                      default = "8h";
                      description = "Maximum validity in seconds (s), minutes (m), or hours (h).";
                    };
                  };
                }
              );
            };

            projects_dir = mkOption {
              type = types.str;
              default = "~/Projects";
              description = "Default directory for local projects.";
            };

            worktrees_dir = mkOption {
              type = types.str;
              default = "~/.piquel/worktrees";
              description = "Default directory for managed project worktrees.";
            };

            default_session = mkOption {
              type = types.str;
              default = "default";
              description = "Global default session template name.";
            };

            sessions = mkOption {
              type = types.attrsOf sessionConfigType;
              default = { };
              description = "Named reusable session templates.";
            };

            projects = mkOption {
              type = types.listOf projectConfigType;
              default = [ ];
              description = "Configured projects.";
            };

            machines = mkOption {
              type = types.listOf machineConfigType;
              default = [ ];
              description = "Configured SSH machines.";
            };
          };
      };
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
  };
}
