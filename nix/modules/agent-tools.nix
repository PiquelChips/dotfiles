{ ... }:
let
  agentsFile = ../../config/agents/AGENTS.md;
  skillsDirectory = ../../config/agents/skills;
  claudeSettings = ../../config/claude/settings.json;
  etcRoot = "/etc/dotfiles-agent-tools";

  etcFiles = {
    "dotfiles-agent-tools/AGENTS.md".source = agentsFile;
    "dotfiles-agent-tools/skills".source = skillsDirectory;
    "dotfiles-agent-tools/claude-settings.json".source = claudeSettings;
  };

  # Keep the skill directories writable for tools that install their own skills.
  links = {
    ".claude/CLAUDE.md" = "AGENTS.md";
    ".claude/settings.json" = "claude-settings.json";
    ".gemini/AGENTS.md" = "AGENTS.md";
    ".codex/AGENTS.md" = "AGENTS.md";
    ".agents/skills" = "skills";
  };

  skillDirs = [
    ".claude/skills"
    ".gemini/config/skills"
  ];
in
{
  flake.nixosModules.agent-tools =
    { lib, username, ... }:
    {
      environment.etc = etcFiles;

      systemd.user.services.nixos-activation.preStart = ''
        if [[ "$USER" == "${username}" ]]; then
          for dir in ${lib.concatStringsSep " " skillDirs}; do
            for link in "$HOME/$dir/"*; do
              if [[ -L "$link" && ! -e "$link" && "$(readlink "$link")" == "${etcRoot}/skills/''${link##*/}" ]]; then
                unlink "$link"
              fi
            done
          done
        fi
      '';

      systemd.user.tmpfiles.users.${username}.rules =
        map (dir: "d %h/${dir} :0700") (
          [
            ".claude"
            ".gemini"
            ".gemini/config"
            ".codex"
            ".agents"
          ]
          ++ skillDirs
        )
        ++ lib.mapAttrsToList (target: source: "L %h/${target} - - - - ${etcRoot}/${source}") links
        ++ lib.concatMap (
          dir:
          map (skill: "L %h/${dir}/${skill} - - - - ${etcRoot}/skills/${skill}") (
            builtins.attrNames (builtins.readDir skillsDirectory)
          )
        ) skillDirs;
    };

  flake.darwinModules.agent-tools =
    { lib, username, ... }:
    let
      home = "/Users/${username}";
    in
    {
      environment.etc = etcFiles;

      system.activationScripts.postActivation.text = ''
        install -d -m 0700 -o ${username} -g staff \
          ${home}/.claude ${home}/.claude/skills \
          ${home}/.gemini ${home}/.gemini/config ${home}/.gemini/config/skills \
          ${home}/.codex ${home}/.agents
        ${lib.concatStringsSep "\n" (
          lib.mapAttrsToList (target: source: "ln -sfn ${etcRoot}/${source} ${home}/${target}") links
        )}

        for skillsDir in ${lib.concatMapStringsSep " " (dir: "${home}/${dir}") skillDirs}; do
          for skill in ${etcRoot}/skills/*; do
            ln -sfn "$skill" "$skillsDir/$(basename "$skill")"
          done
          # Drop links to skills that were removed from the dotfiles.
          find "$skillsDir" -maxdepth 1 -type l ! -exec test -e {} \; -delete
        done

        chown -h ${username}:staff \
          ${home}/.claude/CLAUDE.md ${home}/.claude/settings.json ${home}/.claude/skills/* \
          ${home}/.gemini/AGENTS.md ${home}/.gemini/config/skills/* \
          ${home}/.codex/AGENTS.md ${home}/.agents/skills
      '';
    };
}
