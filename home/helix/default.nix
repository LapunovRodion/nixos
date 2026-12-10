{ pkgs, ... }:

{
  programs.helix = {
    enable = true;
    defaultEditor = true;
    extraPackages = [
      pkgs.nil
      pkgs.nixfmt
    ];

    settings = {
      theme = "doki";
      editor = {
        line-number = "relative";
        true-color = true;
        bufferline = "multiple";
        indent-guides.render = true;
        soft-wrap.enable = true;
      };
    };

    # Upstream: https://github.com/gokayburuc/helix-themes/blob/main/doki.toml
    # Keep Doki's syntax and popup colors, but let Kitty draw the main background.
    themes.doki = (builtins.fromTOML (builtins.readFile ./doki.toml)) // {
      "ui.background" = { };
      "ui.linenr" = { fg = "orange"; };
      "ui.linenr.selected" = {
        fg = "yellow";
        modifiers = [ "bold" ];
      };
      "ui.virtual.indent-guide" = { fg = "gray"; };
    };

    languages.language = [
      {
        name = "nix";
        formatter.command = "nixfmt";
      }
    ];
  };
}
