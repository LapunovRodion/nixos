{
  description = "artur NixOS: laptop + desktop, umbriel + noctalia + hysteria + claude";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Отдельный пин llama + CUDA: nfu его не трогает, nflu обновляет отдельно.
    llama-nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Плагины noctalia. Витрина внутри шелла ставит их императивно в
    # ~/.local/state/noctalia/plugins — на новой машине это пришлось бы
    # повторять руками. Вместо этого репозитории пиннятся здесь и
    # подключаются как источники вида kind = "path" (см. home/noctalia.nix):
    # noctalia читает файлы плагина прямо из каталога источника, а /nix/store
    # каталогом быть вполне может. Раскладка репозиториев — плоская,
    # <плагин>/plugin.toml, ровно та, которую ждёт сканер.
    # Обновление плагинов: nix flake update noctalia-official-plugins (или
    # -community-) → rebuild. Кнопка Update в витрине при этом не работает —
    # она умеет только git-источники, и это осознанный размен.
    noctalia-official-plugins = {
      url = "github:noctalia-dev/official-plugins";
      flake = false;
    };
    noctalia-community-plugins = {
      url = "github:noctalia-dev/community-plugins";
      flake = false;
    };

    luciole.url = "github:noctalia-dev/luciole";

    clin-rs = {
      url = "github:reekta92/clin-rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # agenix — секреты в git в зашифрованном виде (age поверх ssh-ключей).
    # Расшифровка на этапе активации системы, ключом хоста.
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # rea — реверс-инжиниринг агентами. Две части: MCP-сервер (npm rea-agents,
    # запускается через npx) и скилл reverse-engineer-anything. Скилл — отсюда,
    # симлинком из home.nix; сервер зарегистрирован в ~/.claude.json командой
    #   claude mcp add --scope user rea -- npx -y rea-agents@6.9.0 mcp
    # Пин на тег релиза, чтобы скилл совпадал с версией сервера. Обновление:
    # сменить тег здесь и версию в `claude mcp add` (remove + add) одновременно.
    rea = {
      url = "github:morluto/rea/rea-agents-6.9.0";
      flake = false;
    };

    # nixvim — neovim, целиком описанный на nix (декларативно, в git).
    nixvim = {
      url = "github:nix-community/nixvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # zen-browser — нет в nixpkgs, ставится своим flake.
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # claude-desktop (Linux) — нет в nixpkgs. Официальный .deb от Anthropic
    # (не community-стаб с заглушенными нативными модулями, как был раньше
    # у k3d3/claude-desktop-linux-flake), репакованный под Nix; апстрим сам
    # бампает version+hash ежедневной GitHub Action по apt-индексу Anthropic.
    # Несёт свой nixosModules.default (программа programs.claude-desktop,
    # см. modules/common.nix) — в т.ч. системную обвязку для Cowork
    # (VM-песочница агента): OVMF, virtiofsd, vhost_vsock, группа kvm.
    claude-desktop = {
      url = "github:nmcbride/claude-desktop-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Hermes Agent (Nous Research) — отсюда только официальный Hermes Desktop
    # (packages.desktop), сам агент живёт на сервере docker. Без follows на
    # nixpkgs: питоновское окружение собрано uv2nix под свой пин nixpkgs.
    # Обновление: nix flake update hermes-agent → rebuild.
    hermes-agent.url = "github:NousResearch/hermes-agent";

    # Готовые Linux-артефакты. Хэши записывает nix flake lock.
    freshgram = {
      url = "file+https://github.com/Snowy-Fluffy/freshGram/releases/download/v7.6.0/freshGram.AppImage";
      flake = false;
    };
    lyth-mono = {
      url = "file+https://github.com/why-trv/LythMono/releases/download/v0.10.0/LythMonoTermNerdFont.zip";
      flake = false;
    };
    tridactyl = {
      url = "file+https://addons.mozilla.org/firefox/downloads/file/5014416/tridactyl_vim-1.25.1.xpi";
      flake = false;
    };

    # Готовая сборка DevTools MCP включает Chromium DevTools frontend.
    chrome-devtools-mcp-src = {
      url = "tarball+https://registry.npmjs.org/chrome-devtools-mcp/-/chrome-devtools-mcp-1.13.0.tgz";
      flake = false;
    };

    qmd.url = "github:tobi/qmd";
    chartli = {
      url = "github:ahmadawais/chartli";
      flake = false;
    };
    superpowers = {
      url = "github:obra/superpowers";
      flake = false;
    };
    pi-packages = {
      url = "github:gotgenes/pi-packages";
      flake = false;
    };
    pi-context-mode = {
      url = "git+https://github.com/mksglu/context-mode.git";
      flake = false;
    };
    pi-memory = {
      url = "github:jayzeng/pi-memory";
      flake = false;
    };
    pi-pretty = {
      url = "github:heyhuynhgiabuu/pi-pretty";
      flake = false;
    };
    pi-open-tui = {
      # 0.4.7 supports the Pi 1.5.x extension API.
      url = "github:OldSuns/pi-open-tui/55a32b1ab8fcf494213e64e8601edc2cef177b02";
      flake = false;
    };
    pi-btw = {
      url = "github:dbachelder/pi-btw";
      flake = false;
    };
    pi-file-diff = {
      url = "github:wrc093/pi-file-diff";
      flake = false;
    };
    pi-pretty-task = {
      url = "github:mystery4f/pi-pretty-task";
      flake = false;
    };
    rpiv-mono = {
      url = "github:juicesharp/rpiv-mono";
      flake = false;
    };
    pi-web-access = {
      url = "github:nicobailon/pi-web-access";
      flake = false;
    };
    billion-context = {
      url = "github:ranxianglei/billion-context";
      flake = false;
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pi-nix = {
      url = "github:bovf/pi-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # nix-index-database — готовая база nix-index, пересобирается апстримом
    # раз в неделю. Без неё nix-index требовал ручного `nix-index` (несколько
    # минут), и command-not-found в fish молчал. Заодно даёт comma:
    # `, cowsay hi` — запустить программу, не устанавливая.
    # Обновление базы: nix flake update nix-index-database → rebuild.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, ... }@inputs:
    let
      system = "x86_64-linux";
      mkHost =
        hostModule:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit inputs; };
          modules = [
            ./modules
            hostModule
          ];
        };
    in
    {
      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt;
      nixosConfigurations = {
        laptop = mkHost ./hosts/laptop;
        desktop = mkHost ./hosts/desktop;
      };
    };
}
