{ config, inputs, lib, pkgs, ... }:

let
  superpowers = pkgs.fetchFromGitHub {
    owner = "obra";
    repo = "superpowers";
    tag = "v7.0.2";
    hash = "sha256-rP5YsyGuPd9YSW/Fj3aukrq1bLuV+nwwQMK4JaZQgkI=";
  };
  plannotator = pkgs.callPackage ../../pkgs/plannotator-pi { };
  remotePi = pkgs.callPackage ../../pkgs/remote-pi { };
  extras = pkgs.callPackage ../../pkgs/pi-extras { };
  npm = "${extras}/node_modules";
  tuios = inputs.tuios.packages.${pkgs.stdenv.hostPlatform.system}.default;
  billionConfig = pkgs.writeText "pi-billion-context.json" (builtins.toJSON {
    pi.subagents = false;
  });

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
    cp -r "${npm}/context-mode/pi/skills/." "$out/skills/"
    cp -r "$project/.pi/prompts" "$out/prompts"
    ln -s ${superpowers}/skills/* "$out/skills/"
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
  home.sessionVariables.PI_MEMORY_EXIT_SUMMARY = "0";

  home.packages = [
    extras
    (pkgs.writeShellScriptBin "pi-kitesurf" ''
      export PI_KITESURF=1
      exec pi "$@"
    '')
    (pkgs.writeShellScriptBin "pi-billion-context" ''
      export PI_CONTEXT_MODE=0
      export BILI_CONFIG_FILE="${billionConfig}"
      exec pi --extension "${npm}/billion-context/dist/agent/billion-context.js" "$@"
    '')
  ];

  home.file = {
    ".pi/agent/models.json".text = builtins.toJSON {
      providers.abacus = {
        baseUrl = "https://routellm.abacus.ai/v1";
        api = "openai-completions";
        apiKey = "$ABACUS_API_KEY";
        models = [{ id = "route-llm"; }];
      };
    };
    ".pi/agent/extensions/superpowers".source = superpowers;
    ".pi/agent/extensions/plannotator".source = "${plannotator}/node_modules/@plannotator/pi-extension";
    ".pi/agent/extensions/remote-pi.ts".text = ''
      export default async function (pi) {
        process.env.REMOTE_PI_RELAY = "https://remote-pi.home.coresim.win";
        const { default: load } = await import("${remotePi}/node_modules/remote-pi/dist/index.js");
        await load(pi);
      }
    '';
    ".pi/agent/extensions/tuios-agent-state.ts".source = "${piResources}/tuios-agent-state.ts";
    ".pi/agent/extensions/nixos.ts".source = ./nixos.ts;
    ".pi/agent/extensions/modes.ts".source = ./modes.ts;
    ".pi/agent/extensions/pi-subagents".source = "${npm}/@gotgenes/pi-subagents";
    ".pi/agent/extensions/pi-pretty".source = "${npm}/@heyhuynhgiabuu/pi-pretty";
    ".pi/agent/extensions/pi-memory".source = "${npm}/pi-memory";
    ".pi/agent/extensions/pi-web-access".source = "${npm}/pi-web-access";
    ".pi/agent/extensions/context-mode.ts".text = ''
      export default async function (pi) {
        if (process.env.PI_CONTEXT_MODE === "0") return;
        const { default: load } = await import("${npm}/context-mode/pi/index.js");
        await load(pi);
      }
    '';
    ".pi/agent/extensions/browsers.ts".text = ''
      import { mkdtempSync } from "node:fs";
      import { tmpdir } from "node:os";
      import { join } from "node:path";

      export default function (pi) {
        pi.registerMcpServer("playwright", {
          command: "${extras}/bin/playwright-mcp",
          args: ["--headless", "--isolated", "--executable-path", "${pkgs.chromium}/bin/chromium"],
          env: { PLAYWRIGHT_MCP_OUTPUT_DIR: mkdtempSync(join(tmpdir(), "pi-playwright-")) },
          exposure: "deferred",
          description: "Local Chromium for UI testing",
        });
        pi.registerMcpServer("kitesurf", {
          command: "${extras}/bin/chrome-devtools-mcp",
          args: ["--wsEndpoint=wss://kitesurf.dev/devtools/browser"],
          exposure: "deferred",
          enabled: process.env.PI_KITESURF === "1",
          description: "Cloudflare Kitesurf playground for public pages",
        });
      }
    '';
    ".pi/agent/agents/scout.md".source = ./scout.md;
    ".pi/agent/agents/reviewer.md".source = ./reviewer.md;
    ".pi/agent/pi-pretty.json".text = builtins.toJSON {
      disableTools = [ "bash" "find" "grep" ];
      fff.enabled = false;
    };
    ".pi/agent/web-search.json".text = builtins.toJSON {
      searchProvider = "exa";
      githubClone.enabled = false;
    };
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
