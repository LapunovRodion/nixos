# NixOS для laptop и desktop

`flake.nix` объявляет источники и две цели сборки. Оба хоста используют общие модули NixOS и Home Manager для пользователя artur.

| Что менять | Где искать |
| --- | --- |
| Мониторы, видеокарта, сон, диски | `hosts/laptop/` и `hosts/desktop/` |
| Состав системы | `modules/default.nix` |
| Общие настройки Nix и ОС | `modules/base.nix` |
| Hysteria, Tailscale, SSH и прокси | `modules/networking.nix` |
| Claude Desktop, Cowork, установки агентов | `modules/agents.nix` |
| Состав пользовательской конфигурации | `home/default.nix` |
| Claude Code, интеграции и тема | `home/claude/` |
| Pi, модели и расширения | `home/pi/` |
| Zen, Noctalia, Kitty, Yazi | Одноимённые каталоги в `home/` |
| Fish, `nfu`, Starship, fzf | `home/shell.nix` |
| Локальные рецепты сборки | `pkgs/` |
| Версии внешних источников | `flake.nix` и `flake.lock` |

## Обновление

В Fish `nfu` обновляет входы в `flake.lock` (кроме `llama-nixpkgs`, `qmd` и `seppia-nixpkgs`) и проверяет новый релиз FreshGram. QMD обновляется отдельно через `nfu qmd`, а набор пакетов и CUDA для Seppia на `desktop` — через `nfu seppia-nixpkgs`. `nfu <имя-входа>` обновляет только выбранный вход, а `nfu freshgram` — только FreshGram. Для FreshGram версия и SHA-256 берутся из GitHub API без скачивания AppImage; файл скачается при сборке пакета. `nfu --vpn` (или `nfu --proxy`) выполняет обновление через локальный прокси Hysteria; имя входа можно указать после флага, например `nfu --vpn lyth-mono`.

Plannotator CLI берётся из `llm-agents`. Расширения Plannotator и Remote Pi подключаются к Pi из `pi-nix`. Чтобы обновить эти входы, выполни `nix flake update llm-agents pi-nix`, затем пересобери конфигурацию. Версии расширений зависят от релизов, упакованных в `pi-nix`.

Версия готового Chrome DevTools MCP задана в URL входа `chrome-devtools-mcp-src`. REA MCP регистрируется отдельно в Claude Code.

```sh
nix flake check --no-build
nix build --no-link .#nixosConfigurations.laptop.config.system.build.toplevel .#nixosConfigurations.desktop.config.system.build.toplevel
```

На нужной машине выбери `laptop` или `desktop` после `#`.

```sh
sudo nixos-rebuild test --flake .#laptop
sudo nixos-rebuild switch --flake .#laptop
```

`test` применяет конфигурацию до перезагрузки. `switch` также делает её загрузочной.
