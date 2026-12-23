{ config, lib, pkgs, ... }:

let
  pluginDir = "herdr/local-plugins/plannotator-tui";
  configHome = config.xdg.configHome;
  toml = pkgs.formats.toml { };
  reviewCommand = key: action: description: {
    inherit key description;
    type = "plugin_action";
    command = "plannotator-tui.${action}";
  };
  reviewAction = id: title: {
    inherit id title;
    contexts = [ "pane" ];
    command = [ "plannotator-tui" "herdr" id ];
  };
in
{
  xdg.configFile."herdr/config.toml".source = toml.generate "herdr-config.toml" {
    keys.command = [
      (reviewCommand "prefix+shift+d" "review" "Review Git changes in Plannotator")
      (reviewCommand "prefix+shift+o" "last" "Annotate an agent reply in Plannotator")
    ];
  };

  # Reuse the packaged Plannotator TUI instead of downloading a second copy.
  xdg.configFile."${pluginDir}/herdr-plugin.toml".source = toml.generate "plannotator-herdr-plugin.toml" {
    id = "plannotator-tui";
    name = "Plannotator TUI";
    version = "1.0.0";
    min_herdr_version = "0.8.0";
    platforms = [ "linux" ];
    panes = [
      {
        id = "doc";
        title = "Plannotator TUI";
        placement = "overlay";
        command = [ "plannotator-tui" "herdr" "pane" ];
      }
    ];
    actions = [
      (reviewAction "review" "Review Git changes in Plannotator")
      (reviewAction "last" "Annotate an agent reply in Plannotator")
    ];
  };

  home.activation.linkHerdrPlannotator = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run env XDG_CONFIG_HOME=${lib.escapeShellArg configHome} \
      ${pkgs.herdr}/bin/herdr plugin link ${lib.escapeShellArg "${configHome}/${pluginDir}"}
  '';
}
