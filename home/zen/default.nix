{
  lib,
  osConfig,
  pkgs,
  ...
}:

{
  xdg.configFile."tridactyl/tridactylrc".source = ./tridactylrc;

  # Noctalia дописывает настройки и @import в обычные файлы профиля.
  home.activation.zenProfile = lib.mkIf (osConfig.local.zenProfileDir != null) (
    lib.hm.dag.entryAfter [ "linkGeneration" ] (
      let
        userJs = pkgs.writeText "zen-user.js" ''
          // Моноширинный на страницах: <pre>, <code>, любой листинг.
          // Раздельно для латиницы и кириллицы — Firefox держит настройку
          // шрифта на каждую систему письма, и одной x-western мало:
          // на русских страницах язык определяется как x-cyrillic.
          // Без суффикса Mono, в отличие от kitty: там он нужен, чтобы
          // иконочные глифы не ломали сетку терминала, а на веб-странице
          // ужимать нечего.
          user_pref("font.name.monospace.x-western", "JetBrainsMono Nerd Font");
          user_pref("font.name.monospace.x-cyrillic", "JetBrainsMono Nerd Font");

          // Своя стартовая страница. Живёт НА СЕРВЕРЕ отдельным сервисом
          // (/opt/startpage: nginx на 127.0.0.1:8095 + tailscale serve на :8445),
          // локальной копии сознательно нет — страница одна для всех устройств.
          // Обратная сторона: без поднятого tailscale вместо неё будет ошибка сети.
          //
          // Это кнопка «домой» и новые окна. НОВУЮ ВКЛАДКУ так не подменить:
          // у Zen нет настройки под кастомный URL, zen.urlbar.replace-newtab лишь
          // возвращает старую страницу — это делает Tridactyl (set newtab в
          // home/tridactyl/tridactylrc).
          //
          // browser.startup.page здесь сознательно не задан: в профиле его нет,
          // значит работает дефолт сборки, а жёсткая единица отобрала бы
          // восстановление прошлой сессии при запуске.
          user_pref("browser.startup.homepage", "https://server.taila27ec6.ts.net:8445");

          // Прозрачное окно на Linux (см. zen/transparent.css).
          user_pref("zen.widget.linux.transparency", true);
          // Иначе неактивное окно заливается серым (InactiveCaption) поверх прозрачности.
          user_pref("zen.view.grey-out-inactive-windows", false);
          // Compact-режим (сайдбар выплывает по наведению) — одинаково на обеих
          // машинах; подложка под него — .zen-toolbar-background в transparent.css.
          user_pref("zen.view.compact.enable-at-startup", true);
          // Ctrl+Tab — по недавно использованным, как Alt+Tab.
          user_pref("browser.ctrlTab.sortByRecentlyUsed", true);
          user_pref("devtools.chrome.enabled", true);
          user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
        '';

        # Хоткеи: Zen хранит их в Firefox CustomKeys (about:keyboard) —
        # customKeys.json в профиле, только отличия от дефолта, {} = снят.
        # Ребилд восстанавливает перечисленные здесь бинды.
        # Шпаргалка F1 (zen/chrome.js) читает живые бинды, её трогать не надо.
        customKeys = pkgs.writeText "zen-customKeys.json" (
          builtins.toJSON (
            # Воркспейсы — Ctrl+1…5; Alt+цифры остаются вкладкам (у Zen по
            # умолчанию они делят Alt+цифры, поэтому 6…10 сняты).
            lib.genAttrs (map (n: "zen-workspace-switch-${toString n}") (lib.range 6 10)) (_: { })
            // lib.listToAttrs (
              map (n: {
                name = "zen-workspace-switch-${toString n}";
                value = {
                  modifiers = "accel";
                  key = toString n;
                };
              }) (lib.range 1 5)
            )
            // {
              # Были в профиле до декларативного файла — сохранены как есть.
              key_openAddons = {
                modifiers = "accel,shift";
                key = "A";
              };
              key_inspector = {
                modifiers = "accel,shift";
                key = "L";
              };
              # Поиск по всем вкладкам; дефолтный Ctrl+Shift+A занят дополнениями.
              key_searchTabs = {
                modifiers = "accel,alt";
                key = "A";
              };
              zen-duplicate-tab = {
                modifiers = "accel,alt";
                key = "D";
              };
              # Дефолт Ctrl+Shift+* неудобен. Ctrl+Alt+N — у Little Zen
              # (zen-new-little-window, дефолт Twilight), Ctrl+Alt+S — у
              # сайдбара compact mode, поэтому P.
              zen-new-empty-split-view = {
                modifiers = "accel,alt";
                key = "P";
              };
            }
          )
        );
      in
      ''
        run ${lib.getExe pkgs.python3} ${./apply-profile.py} "$HOME/.config/zen" \
          ${lib.escapeShellArg osConfig.local.zenProfileDir} ${userJs} ${customKeys} ${./transparent.css}
      ''
    )
  );
}
