{ lib, pkgs, ... }:

let
  kbd = import ../keyboard-ru.nix { inherit lib; };

  # ---- зеркальные биндинги yazi ----
  #
  # Штатные бинды yazi (их около сотни) лежат отдельным сгенерированным
  # файлом, свои — зеркалятся функцией ниже прямо на месте, в keymap.
  yaziRu = import ./keymap-ru.nix;

  # Каждой записи keymap подставляет кириллическую клавишу, оставляя run и
  # desc. Записи, где переводить нечего (<C-y>, <Esc>), выбрасываются:
  # дубликат один в один только замусорил бы справку.
  yaziMirror =
    let
      swap =
        e:
        let
          keys = if builtins.isList e.on then e.on else [ e.on ];
          ru = map (k: kbd.mirrorMap.${k} or k) keys;
        in
        if ru == keys then null else e // { on = if builtins.isList e.on then ru else builtins.head ru; };
    in
    entries: lib.filter (e: e != null) (map swap entries);
in
{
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
      # Свои бинды и их зеркала идут ПЕРЕД зеркалами штатных: в prepend_keymap
      # выигрывает первое совпадение, а переопределения ниже (l → smart-enter,
      # p → smart-paste, f → jump-to-char) должны победить и в русской
      # раскладке тоже, а не откатиться к заводскому поведению yazi.
      mgr.prepend_keymap =
        let
          own = [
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
          ];
        in
        own ++ yaziMirror own ++ yaziRu.mgr;

      # Остальные режимы своих биндов не имеют — только зеркала штатных.
      # input и cmp сознательно не зеркалятся: там набирают текст, и подмена
      # кириллицы на латиницу сломала бы ввод (см. home/yazi-keymap-ru.nix).
      tasks.prepend_keymap = yaziRu.tasks;
      spot.prepend_keymap = yaziRu.spot;
      pick.prepend_keymap = yaziRu.pick;
      confirm.prepend_keymap = yaziRu.confirm;
      help.prepend_keymap = yaziRu.help;
    };
  };
}
