{ config, inputs, lib, pkgs, ... }:

let
  superpowers = pkgs.fetchFromGitHub {
    owner = "obra";
    repo = "superpowers";
    tag = "v7.0.2";
    hash = "sha256-rP5YsyGuPd9YSW/Fj3aukrq1bLuV+nwwQMK4JaZQgkI=";
  };
  ponytail = pkgs.fetchFromGitHub {
    owner = "DietrichGebert";
    repo = "ponytail";
    tag = "v4.9.0";
    hash = "sha256-8cYggVltBAlZ/Zj4pl1bOu7mQdZFXCmDGW4RSpvRA+w=";
  };
  plannotator = pkgs.callPackage ../../pkgs/plannotator-pi { };
  tuios = inputs.tuios.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # Генерируем ресурсы штатными установщиками при сборке Nix.
  piResources = pkgs.runCommand "pi-agent-resources" {
    nativeBuildInputs = [ pkgs.openspec tuios ];
  } ''
    export HOME="$TMPDIR/home"
    export XDG_CONFIG_HOME="$HOME/.config"
    export PI_CODING_AGENT_DIR="$HOME/.pi/agent"
    export OPENSPEC_TELEMETRY=0
    export OPENSPEC_NO_UPDATE_CHECK=1

    project="$TMPDIR/project"
    mkdir -p "$project" "$PI_CODING_AGENT_DIR" "$out/skills"
    # Nix даёт сборщику PTY без размера окна. Отключаем анимацию ora.
    TERM=dumb CI=1 openspec init --tools pi --profile core --no-animation "$project"
    tuios integration install pi

    cp "$PI_CODING_AGENT_DIR/extensions/tuios-agent-state.ts" "$out/"
    cp -r "$HOME/.agents/skills/tuios" "$project/.pi/skills/"* "$out/skills/"
    cp -r "$project/.pi/prompts" "$out/prompts"
    ln -s ${superpowers}/skills/* ${ponytail}/skills/* "$out/skills/"
  '';

  noctalia = config.programs.noctalia.package;
  initialTheme = pkgs.runCommand "pi-noctalia-theme.json" {
    nativeBuildInputs = [ noctalia ];
  } ''
    export HOME="$TMPDIR"
    noctalia theme ${noctalia}/share/noctalia/assets/noctalia-wallpaper.png \
      --dark --scheme vibrant --render "${./theme.json.in}:$out"
  '';
in
{
  home.file = {
    ".pi/agent/extensions/superpowers".source = superpowers;
    ".pi/agent/extensions/ponytail".source = ponytail;
    ".pi/agent/extensions/plannotator".source = "${plannotator}/node_modules/@plannotator/pi-extension";
    ".pi/agent/extensions/tuios-agent-state.ts".source = "${piResources}/tuios-agent-state.ts";
    ".pi/agent/extensions/nixos.ts".source = ./nixos.ts;
    ".pi/agent/skills" = {
      source = "${piResources}/skills";
      recursive = true;
    };
    ".pi/agent/prompts" = {
      source = "${piResources}/prompts";
      recursive = true;
    };
  };

  # Пока Noctalia не сгенерировала палитру текущих обоев, доступна стартовая.
  home.activation.piInitialTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    theme="$HOME/.pi/agent/themes/noctalia.json"
    if [[ ! -e "$theme" && ! -L "$theme" ]]; then
      run install -Dm644 ${initialTheme} "$theme"
    fi
  '';
}
