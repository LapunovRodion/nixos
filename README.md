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

## Herdr и Pi

В Kitty запусти `herdr`, затем `pi` в панели. Расширение Herdr для Pi передаёт состояние агента и позволяет восстановить его сессию. `Ctrl+B`, затем `Q` отсоединяет клиент, не останавливая панели.

В Herdr нажми `Ctrl+B`, затем `Shift+D` для ревью Git-изменений в Plannotator TUI или `Shift+O` для выбора ответа агента. Открывай ревью из панели нужного агента: `E` в Plannotator отправляет комментарии в исходную панель. В самом Pi по-прежнему есть `/plannotator-review-tui`.

## Обновление

В Fish `nfu` обновляет входы в `flake.lock`, кроме `qmd`, и проверяет новый релиз FreshGram. QMD обновляется отдельно через `nfu qmd`. `nfu <имя-входа>` обновляет только выбранный вход, а `nfu freshgram` — только FreshGram. Для FreshGram версия и SHA-256 берутся из GitHub API без скачивания AppImage; файл скачается при сборке пакета. `nfu --vpn` (или `nfu --proxy`) выполняет обновление через локальный прокси Hysteria; имя входа можно указать после флага, например `nfu --vpn lyth-mono`.

Plannotator CLI и браузерное расширение Pi берутся из `llm-agents`. Чтобы обновить их, выполни `nix flake update llm-agents`; версия Plannotator TUI закреплена отдельно в `home/pi/default.nix`.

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
