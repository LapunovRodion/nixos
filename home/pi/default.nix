{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  piExtensions = inputs.pi-nix.overlays.pi-packages pkgs pkgs;
  remotePi = piExtensions.remote-pi.overrideAttrs (old: {
    postInstall = (old.postInstall or "") + ''
      # nixpkgs installs Pi's host modules under pi-monorepo.
      host=${pkgs.pi-coding-agent}/lib/node_modules/pi-monorepo
      ln -sfn "$host" "$out/node_modules/@earendil-works/pi-coding-agent"
      ln -sfn "$host/node_modules/@earendil-works/pi-tui" "$out/node_modules/@earendil-works/pi-tui"
      ln -sfn "$host/node_modules/typebox" "$out/node_modules/typebox"
    '';
  });
  inherit (pkgs.stdenv.hostPlatform) system;
  # Reuse the CLI source and offline Bun cache from the same flake input.
  plannotatorPi = inputs.llm-agents.packages.${system}.plannotator.overrideAttrs (old: {
    pname = "plannotator-pi-extension";
    nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.nodejs ];
    postBuild = ''
      bun run --cwd apps/pi-extension build
      # Vendored html-assets imports parse5, missing from the extension's runtime dependencies.
      bun build packages/shared/html-assets.ts --target=node --format=esm \
        --outfile=apps/pi-extension/generated/html-assets.ts
      (cd apps/pi-extension && npm pack --ignore-scripts --pack-destination "$TMPDIR")
    '';
    installPhase = ''
      runHook preInstall
      rm -rf node_modules apps/*/node_modules packages/*/node_modules
      bun install --offline --frozen-lockfile --ignore-scripts --production \
        --linker=isolated --filter @plannotator/pi-extension

      extension="$out/apps/pi-extension"
      mkdir -p "$extension" "$out/node_modules"
      tar -xf "$TMPDIR/plannotator-pi-extension-${old.version}.tgz" -C "$extension" --strip-components=1
      cp -r apps/pi-extension/node_modules "$extension/"
      cp -r node_modules/.bun "$out/node_modules/"
      runHook postInstall
    '';
    doInstallCheck = false;
  });
  plannotatorTui = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "plannotator-tui";
    version = "0.24.0";
    src = pkgs.fetchurl {
      url = "https://github.com/plannotator/plannotator-tui/releases/download/v${finalAttrs.version}/plannotator-tui-x86_64-unknown-linux-gnu";
      hash = "sha256-F6c8jV5VJQizm4qXyQycTAS/jmwPuXB2YPvwcHmWebI=";
    };
    dontUnpack = true;
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = [ pkgs.stdenv.cc.cc.lib pkgs.zlib ];
    installPhase = ''
      runHook preInstall
      install -Dm755 "$src" "$out/bin/plannotator-tui"
      runHook postInstall
    '';
    meta.platforms = [ "x86_64-linux" ];
  });
  plannotatorTuiExtension = pkgs.runCommand "plannotator-tui-pi-extension.ts" { } ''
    ${plannotatorTui}/bin/plannotator-tui pi install --print > "$out"
    # Keep the existing browser extension's /plannotator-review command.
    substituteInPlace "$out" --replace-fail plannotator-review plannotator-review-tui
  '';
  qmd = inputs.qmd.packages.${system}.default;
  chartli = pkgs.callPackage ../../pkgs/chartli.nix { src = inputs.chartli.outPath; };
  chromeDevtools = pkgs.writeShellScriptBin "chrome-devtools-mcp" ''
    exec "${pkgs.nodejs}/bin/node" "${inputs.chrome-devtools-mcp-src}/out/Default/gen/src/bin/chrome-devtools-mcp.js" "$@"
  '';
  # The published release already contains dist/; no npm build or local lockfile needed.
  piAutocommit = let
    version = "0.3.1";
    release = pkgs.fetchurl {
      url = "https://registry.npmjs.org/@335g/pi-autocommit/-/pi-autocommit-${version}.tgz";
      hash = "sha512-Ywd04JEVJ71g4GBJyKbWQqBdrJ06qXpc8ZH0bmN5bmr2Dd6ta/k3gFqOcUW1ZQcUTbO4TLAjShVAw4H40itHOA==";
    };
    picomatch = pkgs.fetchurl {
      url = "https://registry.npmjs.org/picomatch/-/picomatch-4.0.5.tgz";
      hash = "sha512-RvwwcruNjI1ncT5xRakeyS9Lf8lcItv34KD+aif+VH9kduAyfYBipGh12274xtenIPZ119/R9BdTBa8gAwSh0A==";
    };
  in pkgs.runCommand "pi-autocommit-${version}" { } ''
    mkdir -p "$out/node_modules/picomatch"
    tar -xf ${release} -C "$out" --strip-components=1
    tar -xf ${picomatch} -C "$out/node_modules/picomatch" --strip-components=1
  '';
  piCompactTools = pkgs.runCommand "pi-compact-tools" { } ''
    mkdir -p "$out"
    cp ${./compact-tools.ts} "$out/index.ts"
    cp ${./compact-tool-row.ts} "$out/compact-tool-row.ts"
  '';
  piOpenTui = pkgs.callPackage ../../pkgs/pi-extension.nix {
    src = inputs.pi-open-tui.outPath;
    files = [
      "extensions"
      "LICENSE"
    ];
    dontNpmBuild = true;
  };
  piFileDiff = pkgs.callPackage ../../pkgs/pi-extension.nix {
    src = inputs.pi-file-diff.outPath;
    files = [
      "src"
      "LICENSE"
    ];
    dontNpmBuild = true;
  };
  rpivTodo = pkgs.runCommand "rpiv-todo" { } ''
    mkdir -p "$out/node_modules/@juicesharp"
    cp -r ${inputs.rpiv-mono}/packages/rpiv-todo/. "$out/"
    ln -s ${inputs.rpiv-mono}/packages/rpiv-config "$out/node_modules/@juicesharp/rpiv-config"
  '';
  rpivAskUserQuestion = pkgs.runCommand "rpiv-ask-user-question" { } ''
    mkdir -p "$out/node_modules/@juicesharp"
    cp -r ${inputs.rpiv-mono}/packages/rpiv-ask-user-question/. "$out/"
    ln -s ${inputs.rpiv-mono}/packages/rpiv-config "$out/node_modules/@juicesharp/rpiv-config"
  '';
  piWebAccess = pkgs.callPackage ../../pkgs/pi-extension.nix {
    src = inputs.pi-web-access.outPath;
    files = [
      "dist"
      "CHANGELOG.md"
      "LICENSE"
    ];
    buildDependencies = [
      "esbuild"
      "typebox"
    ];
    postBuild = ''
      node scripts/pi-extensions-dist.js dist
      npm prune --omit=dev --legacy-peer-deps --ignore-scripts
    '';
  };
  billionContext = pkgs.callPackage ../../pkgs/billion-context.nix {
    src = inputs.billion-context.outPath;
  };
  contextMode = "${inputs.pi-context-mode}/plugins/claude-code";
  tuios = pkgs.tuios;
  billionConfig = pkgs.writeText "pi-billion-context.json" (
    builtins.toJSON {
      pi.subagents = false;
    }
  );

  # Генерируем ресурсы штатными установщиками при сборке Nix.
  piResources =
    pkgs.runCommand "pi-agent-resources"
      {
        nativeBuildInputs = [
          pkgs.openspec
          tuios
        ];
      }
      ''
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
        # OpenSpec и TUIOS устанавливают скиллы в общий каталог агента.
        cp -r "$HOME/.agents/skills/." "$out/skills/"
        cp -r "${contextMode}/pi/skills/." "$out/skills/"
        ln -s ${inputs.pi-pretty-task}/skills/* "$out/skills/"
        ln -s ${inputs.pi-btw}/skills/* "$out/skills/"
        mkdir "$out/skills/chartli"
        # CLI comes from home.packages; the skill should never install it itself.
        awk '/^## Repository example assets$/ { exit }
             /^## Install$/ { skip = 1 }
             /^## What chartli can do$/ { skip = 0 }
             !skip { gsub(/npx chartli/, "chartli"); sub(/Install and use chartli/, "Use chartli"); print }' \
          ${inputs.chartli}/skills/chartli/SKILL.md > "$out/skills/chartli/SKILL.md"
        grep -q '^name: chartli$' "$out/skills/chartli/SKILL.md"
        grep -q '^## What chartli can do$' "$out/skills/chartli/SKILL.md"
        if grep -q 'npx' "$out/skills/chartli/SKILL.md"; then exit 1; fi
      '';

  noctalia = config.programs.noctalia.package;
  openTuiTheme = builtins.fromJSON (builtins.readFile ./theme.json.in);
  initialTheme =
    pkgs.runCommand "pi-noctalia-theme.json"
      {
        nativeBuildInputs = [ noctalia ];
      }
      ''
        export HOME="$TMPDIR"
        noctalia theme ${noctalia}/share/noctalia/assets/noctalia-wallpaper.png \
          --dark --scheme vibrant --render "${./theme.json.in}:$out"
      '';
in
{
  home.sessionVariables.PI_MEMORY_EXIT_SUMMARY = "0";

  home.packages = [
    chartli
    qmd
    chromeDevtools
    plannotatorTui
    pkgs.playwright-mcp
    (pkgs.writeShellScriptBin "pi-kitesurf" ''
      export PI_KITESURF=1
      exec pi "$@"
    '')
    (pkgs.writeShellScriptBin "pi-billion-context" ''
      export PI_CONTEXT_MODE=0
      export BILI_CONFIG_FILE="${billionConfig}"
      exec pi --extension "${billionContext}/dist/agent/billion-context.js" "$@"
    '')
  ];

  home.file = {
    ".pi/agent/extensions/plannotator".source = "${plannotatorPi}/apps/pi-extension";
    ".pi/agent/extensions/plannotator-tui.ts".source = plannotatorTuiExtension;
    ".pi/agent/extensions/remote-pi.ts".text = ''
      export default async function (pi) {
        process.env.REMOTE_PI_RELAY = "https://remote-pi.home.coresim.win";
        const { default: load } = await import("${remotePi}/dist/index.js");
        await load(pi);
      }
    '';
    ".pi/agent/extensions/tuios-agent-state.ts".source = "${piResources}/tuios-agent-state.ts";
    ".pi/agent/extensions/nixos.ts".source = ./nixos.ts;
    ".pi/agent/extensions/modes.ts".source = ./modes.ts;
    ".pi/agent/extensions/pi-subagents".source = "${inputs.pi-packages}/packages/pi-subagents";
    ".pi/agent/extensions/00-compact-tools".source = piCompactTools;
    ".pi/agent/extensions/pi-open-tui".source = piOpenTui;
    ".pi/agent/extensions/pi-btw".source = inputs.pi-btw;
    ".pi/agent/extensions/pi-autocommit".source = piAutocommit;
    ".pi/agent/extensions/pi-file-diff".source = piFileDiff;
    ".pi/agent/extensions/pi-pretty-task".source = inputs.pi-pretty-task;
    ".pi/agent/extensions/rpiv-todo".source = rpivTodo;
    ".pi/agent/extensions/rpiv-ask-user-question".source = rpivAskUserQuestion;
    ".pi/agent/extensions/pi-memory".source = inputs.pi-memory;
    ".pi/agent/extensions/pi-web-access".source = piWebAccess;
    ".pi/agent/extensions/context-mode.ts".text = ''
      export default async function (pi) {
        if (process.env.PI_CONTEXT_MODE === "0") return;
        const { default: load } = await import("${contextMode}/pi/index.js");
        await load(pi);
      }
    '';
    ".pi/agent/extensions/browsers.ts".text = ''
      import { mkdtempSync } from "node:fs";
      import { tmpdir } from "node:os";
      import { join } from "node:path";

      export default function (pi) {
        pi.registerMcpServer("playwright", {
          command: "${pkgs.playwright-mcp}/bin/playwright-mcp",
          args: ["--headless", "--isolated", "--executable-path", "${pkgs.chromium}/bin/chromium"],
          env: { PLAYWRIGHT_MCP_OUTPUT_DIR: mkdtempSync(join(tmpdir(), "pi-playwright-")) },
          exposure: "deferred",
          description: "Local Chromium for UI testing",
        });
        pi.registerMcpServer("kitesurf", {
          command: "${chromeDevtools}/bin/chrome-devtools-mcp",
          args: ["--wsEndpoint=wss://kitesurf.dev/devtools/browser"],
          exposure: "deferred",
          enabled: process.env.PI_KITESURF === "1",
          description: "Cloudflare Kitesurf playground for public pages",
        });
      }
    '';
    ".pi/agent/agents/scout.md".source = ./scout.md;
    ".pi/agent/agents/reviewer.md".source = ./reviewer.md;
    ".pi/agent/open-tui.json".text = builtins.toJSON {
      toolView.mode = "native";
    };
    ".pi/agent/themes/open-tui-mocha.json".text = builtins.toJSON (openTuiTheme // {
      name = "open-tui-mocha";
      vars = {
        primary = "#cba6f7";
        secondary = "#b4befe";
        tertiary = "#89b4fa";
        text = "#cdd6f4";
        muted = "#a6adc8";
        outline = "#7f849c";
        surface = "#0c0c0c";
        panel = "#313244";
        green = "#a6e3a1";
        yellow = "#f9e2af";
        red = "#f38ba8";
      };
      colors = openTuiTheme.colors // {
        userMessageBg = "#27283d";
        userMessageText = "text";
        mdQuoteBorder = "secondary";
        toolPendingBg = "";
        toolSuccessBg = "";
        toolErrorBg = "";
      };
    });
    ".pi/agent/web-search.json".text = builtins.toJSON {
      searchProvider = "exa";
      githubClone.enabled = false;
    };
    ".pi/agent/skills" = {
      source = "${piResources}/skills";
      recursive = true;
    };
  };

  # Внешний вид и обязательные пакеты; сохраняем пакеты, добавленные через pi install.
  home.activation.piAppearance = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    lib.hm.generators.mkImpureConfigMerger {
      inherit pkgs;
      path = "${config.home.homeDirectory}/.pi/agent/settings.json";
      staticSettings = "${pkgs.writeText "pi-appearance.json" (builtins.toJSON {
        theme = "open-tui-mocha";
        tuiMode = "fullscreen";
        quietStartup = "header";
        packages = [ "npm:@dietrichgebert/ponytail" ];
        skills = map (name: "!${name}") [
          "humanizer"
          "remove-ai-writing-indicators"
          "docs"
          "docx"
          "xlsx"
          "pdf"
          "pptx"
          "google-workspace"
          "canvas-design"
          "web-artifacts-builder"
          "artifact-emulator"
          "import-memory"
          "learn"
          "morning"
          "save-to-vault"
          "skill-creator"
        ];
      })}";
      jqOperation = ''
        if ($dynamic | type) == "object" then
          # Drop the old npm entry now that Home Manager links the extension.
          def isAutocommit:
            (if type == "object" then .source else . end) | tostring
            | test("^npm:@335g/pi-autocommit(@.*)?$");
          ($dynamic + $static)
          | .packages = reduce $static.packages[] as $package
              (($dynamic.packages // []) | map(select(isAutocommit | not));
               if index($package) == null then . + [$package] else . end)
        else error("expected a Pi settings object") end
      '';
      format = "json";
      empty = "{}";
    }
  );

  # Пока Noctalia не сгенерировала палитру текущих обоев, доступна стартовая.
  home.activation.piInitialTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    theme="$HOME/.pi/agent/themes/noctalia.json"
    if [[ ! -e "$theme" && ! -L "$theme" ]]; then
      run install -Dm644 ${initialTheme} "$theme"
    fi
  '';
}
