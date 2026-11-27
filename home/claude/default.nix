{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  claudeDir = config.programs.claude-code.configDir;
  tuiosSkill = "${claudeDir}/skills/tuios/SKILL.md";
  tuiosIntegration =
    pkgs.runCommand "tuios-claude-integration" { nativeBuildInputs = [ pkgs.tuios ]; }
      ''
        export HOME="$TMPDIR/home"
        export CLAUDE_CONFIG_DIR="$HOME/.claude"
        mkdir -p "$CLAUDE_CONFIG_DIR" "$out"
        tuios integration install claude-code
        cp "$CLAUDE_CONFIG_DIR/settings.json" "$CLAUDE_CONFIG_DIR/skills/tuios/SKILL.md" "$out/"
      '';
in
{
  programs.claude-code = {
    enable = true;
    package = null; # Команда claude с прокси поставляется в системном профиле.
  };

  home.file = {
    # Путь, на который ссылаются хуки Claude Companion.
    ".local/state/noctalia/plugins/materialized/community/claude-companion".source =
      "${inputs.noctalia-community-plugins}/claude-companion";
    ".claude/skills/reverse-engineer-anything".source =
      "${inputs.rea}/.agents/skills/reverse-engineer-anything";
    "${tuiosSkill}".source = "${tuiosIntegration}/SKILL.md";
  };

  home.activation.tuiosClaudeSkill =
    lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ]
      (lib.hm.generators.mkImpureConfigCleanup { file = config.home.file."${tuiosSkill}"; });

  # Claude и Noctalia пишут в settings.json. Обновляем только хуки tuios.
  home.activation.tuiosClaudeHooks = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    lib.hm.generators.mkImpureConfigMerger {
      inherit pkgs;
      path = "${claudeDir}/settings.json";
      staticSettings = "${tuiosIntegration}/settings.json";
      jqOperation = builtins.readFile ./merge-hooks.jq;
      format = "json";
      empty = "{}";
      mode = "600";
    }
  );
}
