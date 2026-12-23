{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  claudeDir = config.programs.claude-code.configDir;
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
  };

  # Убираем хуки старой интеграции, не трогая хуки Claude Companion.
  home.activation.removeTuiosClaudeHooks = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    lib.hm.generators.mkImpureConfigMerger {
      inherit pkgs;
      path = "${claudeDir}/settings.json";
      staticSettings = pkgs.writeText "empty-claude-settings.json" "{}";
      jqOperation = builtins.readFile ./remove-tuios-hooks.jq;
      format = "json";
      empty = "{}";
      mode = "600";
    }
  );
}
