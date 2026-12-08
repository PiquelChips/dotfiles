{ ... }:
let
  agentsFile = ../../dotfiles/agents/AGENTS.md;
  skillsDirectory = ../../dotfiles/agents/skills;
  claudeSettings = ../../dotfiles/claude/settings.json;
  etcRoot = "/etc/dotfiles-agent-tools";

  etcFiles = {
    "dotfiles-agent-tools/AGENTS.md".source = agentsFile;
    "dotfiles-agent-tools/skills".source = skillsDirectory;
    "dotfiles-agent-tools/claude-settings.json".source = claudeSettings;
  };

  # Links the shared AGENTS.md, skills & Claude settings into a user's home.
  # Claude and Antigravity skills are linked one by one so their skills
  # directories can still hold harness-managed skills. Antigravity ACP loads
  # global rules from ~/.gemini/AGENTS.md (not ~/.gemini/config/AGENTS.md) and
  # global skills from ~/.gemini/config/skills/.
  linkScript =
    {
      home,
      user,
      group,
    }:
    ''
      install -d -m 0700 -o ${user} -g ${group} \
        ${home}/.claude ${home}/.claude/skills \
        ${home}/.gemini ${home}/.gemini/config ${home}/.gemini/config/skills
      ln -sfn ${etcRoot}/AGENTS.md ${home}/.claude/CLAUDE.md
      ln -sfn ${etcRoot}/claude-settings.json ${home}/.claude/settings.json
      ln -sfn ${etcRoot}/AGENTS.md ${home}/.gemini/AGENTS.md

      for skillsDir in ${home}/.claude/skills ${home}/.gemini/config/skills; do
        for skill in ${etcRoot}/skills/*; do
          ln -sfn "$skill" "$skillsDir/$(basename "$skill")"
        done
        # Drop links to skills that were removed from the dotfiles.
        find "$skillsDir" -maxdepth 1 -type l ! -exec test -e {} \; -delete
      done

      chown -h ${user}:${group} \
        ${home}/.claude/CLAUDE.md ${home}/.claude/settings.json ${home}/.claude/skills/* \
        ${home}/.gemini/AGENTS.md ${home}/.gemini/config/skills/*
    '';
in
{
  flake.nixosModules.agent-tools =
    { lib, ... }:
    {
      environment.etc = etcFiles;

      system.activationScripts.agentTools =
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

  flake.darwinModules.agent-tools =
    { ... }:
    {
      environment.etc = etcFiles;

      system.activationScripts.postActivation.text = linkScript {
        home = "/Users/ronan";
        user = "ronan";
        group = "staff";
      };
    };
}
