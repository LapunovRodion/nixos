{ lib, pkgs, ... }:

{
  home.packages = [ pkgs.ripdrag ];

  # Прямой запуск в Kitty: не зависим от того, какой терминал найдёт xdg-open.
  xdg.desktopEntries.yazi = {
    name = "Yazi";
    exec = "${lib.getExe pkgs.kitty} -e ${lib.getExe pkgs.yazi} %u";
    icon = "yazi";
    terminal = false;
    categories = [ "System" "FileTools" "FileManager" ];
    mimeType = [ "inode/directory" ];
  };
  xdg.mimeApps = {
    enable = true;
    defaultApplications."inode/directory" = [ "yazi.desktop" ];
  };

  home.sessionVariables = {
    GTK_USE_PORTAL = "1"; # GTK 3
    GDK_DEBUG = "portals"; # GTK 4
    QT_QPA_PLATFORMTHEME = "xdgdesktopportal";
  };

  xdg.configFile."xdg-desktop-portal-termfilechooser/config".text = ''
    [filechooser]
    cmd=${pkgs.xdg-desktop-portal-termfilechooser}/share/xdg-desktop-portal-termfilechooser/yazi-wrapper.sh
    env=TERMCMD=${lib.getExe pkgs.kitty} --class yazi-filechooser
    env=PATH=${lib.makeBinPath [ pkgs.yazi pkgs.coreutils ]}:/run/current-system/sw/bin
    default_dir=$HOME
    open_mode=suggested
    save_mode=suggested
  '';

  # FileChooser не обслуживает «Показать в папке»: это другой D-Bus-интерфейс.
  xdg.configFile."org.freedesktop.FileManager1.common/config".text = let
    wrapper = pkgs.writeShellScript "yazi-filemanager" ''
      export TERMCMD="${lib.getExe pkgs.kitty} --class yazi"
      export PATH="${lib.makeBinPath [ pkgs.yazi pkgs.coreutils ]}:$PATH"
      exec ${pkgs.bash}/bin/bash ${pkgs.org-freedesktop-filemanager1-common}/share/org.freedesktop.FileManager1.common/yazi-wrapper.sh "$@"
    '';
  in ''
    cmd=${wrapper}
  '';

  # --- файловый менеджер: хук `y` (сменить каталог при выходе) ---
  programs.yazi = {
    enable = true;
    enableFishIntegration = true;

    # Плагины кладутся как есть (setup = false у всех): вызовы require(...)
    # собраны руками в initLua ниже, чтобы настройка была в одном месте,
    # а не размазана между атрибутами и лишним файлом.
    plugins = {
      # mount — список дисков прямо в yazi: клавиша M открывает панель,
      # там смонтировать/отмонтировать флешку. Ходит через udisksctl, поэтому
      # sudo не спрашивает (нужен services.udisks2 — включён в configuration.nix).
      # Точка монтирования получается вида /run/media/artur/<метка тома>.
      mount = pkgs.yaziPlugins.mount;

      # --- внешний вид ---
      full-border = pkgs.yaziPlugins.full-border; # рамка вокруг панелей
      git = pkgs.yaziPlugins.git; # git-статус колонкой в листинге

      # --- поведение ---
      smart-enter = pkgs.yaziPlugins.smart-enter; # l: войти в каталог ИЛИ открыть файл
      smart-filter = pkgs.yaziPlugins.smart-filter; # фильтр, не выходя из режима ввода
      smart-paste = pkgs.yaziPlugins.smart-paste; # вставка в каталог под курсором
      jump-to-char = pkgs.yaziPlugins.jump-to-char; # f<символ>, как в vim
      chmod = pkgs.yaziPlugins.chmod;
      diff = pkgs.yaziPlugins.diff;
      toggle-pane = pkgs.yaziPlugins.toggle-pane;
      zoom = pkgs.yaziPlugins.zoom;

      # --- сторонние, каждый своим input (см. flake.nix) ---
      ouch = pkgs.yaziPlugins.ouch;
      starship = pkgs.yaziPlugins.starship;
    };

    # Тема НЕ трогается: flavor "noctalia" генерит сам noctalia в
    # ~/.config/yazi/flavors/, а theme.toml он же правит своим apply.sh.
    # Отдать theme.toml под home-manager нельзя — HM делает симлинк
    # read-only, и post_hook шаблона на нём падает.
    initLua = ''
      -- Рамка вокруг всех панелей. ROUNDED, чтобы совпадать со скруглениями
      -- бара noctalia и рамками fzf (--border=rounded).
      require("full-border"):setup { set = "rounded" }

      -- Значки git-статуса. order = 1500 — правее размера файла.
      require("git"):setup { order = 1500 }

      -- Приглашение starship в шапке. Конфиг берётся общий, ~/.config/starship.toml,
      -- так что шапка yazi выглядит ровно как приглашение в fish.
      require("starship"):setup()
    '';

    settings = {
      # Фетчеры считаются в фоне на каждый файл в листинге.
      # id снят сознательно: он нужен только для yazi <= v26.1.22, у нас 26.5.
      plugin.prepend_fetchers = [
        {
          url = "*";
          run = "git";
          group = "git";
        }
        {
          url = "*/";
          run = "git";
          group = "git";
        }
      ];

      # Превью архивов через ouch — вместо голого списка имён показывает дерево.
      plugin.prepend_previewers = [
        {
          mime = "application/{*zip,tar,bzip2,7z*,rar,xz,zstd,java-archive}";
          run = "ouch";
        }
      ];
    };

    keymap = {
      # Только английские сочетания, без дублей в справке F1.
      mgr.prepend_keymap = [
        {
          on = "M";
          run = "plugin mount";
          desc = "Диски: смонтировать / отмонтировать";
        }

        # l вместо штатного enter: на каталоге — войти, на файле — открыть.
        {
          on = "l";
          run = "plugin smart-enter";
          desc = "Войти в каталог или открыть файл";
        }

        # f перехвачен у штатного `filter --smart` и отдан прыжку по символу,
        # а фильтр переехал на F — в варианте smart-filter он всё равно лучше:
        # не выходит из ввода и сам проваливается в единственный подошедший каталог.
        {
          on = "f";
          run = "plugin jump-to-char";
          desc = "Прыгнуть к файлу на символ";
        }
        {
          on = "F";
          run = "plugin smart-filter";
          desc = "Умный фильтр";
        }

        # p вместо штатного paste: кладёт в каталог под курсором, а не в текущий.
        {
          on = "p";
          run = "plugin smart-paste";
          desc = "Вставить в каталог под курсором";
        }

        {
          on = [
            "c"
            "m"
          ];
          run = "plugin chmod";
          desc = "chmod на выделенных";
        }

        # Не <C-d>, как советует README плагина: там штатный «полстраницы вниз».
        {
          on = "<C-y>";
          run = "plugin diff";
          desc = "Diff выделенного с файлом под курсором";
        }

        {
          on = "T";
          run = "plugin toggle-pane max-preview";
          desc = "Развернуть / свернуть превью";
        }

        # Не +/-, как советует README: `-` занят штатным symlink.
        # Пара +/= выбрана как соседние клавиши (+ это Shift+=).
        {
          on = "+";
          run = "plugin zoom 1";
          desc = "Приблизить превью";
        }
        {
          on = "=";
          run = "plugin zoom -1";
          desc = "Отдалить превью";
        }

        {
          on = "C";
          run = "plugin ouch";
          desc = "Упаковать в архив";
        }
        {
          on = "<A-d>";
          run = "shell '${lib.getExe pkgs.ripdrag} --all --and-exit %s' --orphan";
          desc = "Перетащить выделенные файлы в другое приложение";
        }
      ];
    };
  };
}
