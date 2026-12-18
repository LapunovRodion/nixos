{ pkgs, ... }:

{
  # --- tuios: мультиплексор ---
  # Пакет — в systemPackages (modules/agents.nix), здесь конфиг. Файл — симлинк
  # в store, только на чтение: настройки из Ctrl+B , и `tuios keybinds unbind`
  # сохраняться не будут — править здесь. Всё, чего нет в файле, tuios берёт
  # по умолчанию (ParseUserConfig добивает пропуски сам).
  xdg.configFile."tuios/config.toml".source = (pkgs.formats.toml { }).generate "tuios-config.toml" {
    appearance = {
      # Фон не рисуем: сквозь tuios виден градиент kitty (backgrounds/*.png).
      background = "off";
      # Без темы — цвета терминала, т.е. палитра noctalia, едущая за обоями.
      # Содержимое панелей перекрашивается сразу (индексы 0..15 рисует kitty);
      # ответы на OSC 10/11 и цвета рамок tuios снимает при старте/attach.
      theme = "";
    };
    keybindings = {
      # ctrl+p — история fish. Палитра остаётся на Ctrl+B P; ctrl+shift+p
      # не годится — в kitty это префикс hints-киттена.
      global.command_palette = [ ];
      # alt+←/→ — переход по словам в fish. Панели: alt+↑/↓ и через лидер.
      terminal_mode = {
        terminal_focus_left = [ ];
        terminal_focus_right = [ ];
      };
    };
    notifications = {
      agent = {
        notify = true;
        states = {
          done = true;
          errored = true;
          needs_input = true;
          idle = false;
          working = false;
        };
      };
      # Почта остаётся в Inbox и доке, но без системных всплывашек.
      mail.notify = false;
    };
    # Сессия переживает закрытие kitty.
    startup.daemon = true;
    # Короткие Bash/чтения Claude Code одобряются из Inbox (Ctrl+B i).
    agents.approvals.enabled = [ "claude-code" ];
  };
}
