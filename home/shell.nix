{
  lib,
  osConfig,
  inputs,
  pkgs,
  ...
}:

{
  # --- fish: логин-шелл (системная сторона — в configuration.nix) ---
  programs.fish = {
    enable = true;
    # Убрать заводское "Welcome to fish, the friendly interactive shell"
    # при каждом открытии терминала. Опция типа lines, поэтому строка
    # ДОПИСЫВАЕТСЯ к тому, что уже вносят другие модули (zoxide и т.д.).
    interactiveShellInit = ''
      set -g fish_greeting ""
    '';
    # =============================================================
    # Сокращения (abbr, не alias): разворачиваются в полную команду
    # прямо в строке ввода, поэтому видно, что именно выполнится, и
    # можно поправить перед Enter.
    #
    # КАК ЗАВЕСТИ СВОЁ: дописать строку `имя = "команда";` ниже, `ns`,
    # открыть НОВЫЙ терминал. В уже открытых старый набор доживёт до
    # закрытия — abbr в fish посессионные.
    #
    # Если курсор должен встать в середину команды, а не в конец,
    # вместо строки пишется набор (маркер % = место курсора):
    #   моё = { setCursor = true; expansion = "команда %-и-хвост"; };
    #
    # Прежде чем занимать короткое имя — проверить, свободно ли оно:
    # `abbr --query имя` и `type имя`. Уже заняты: ls/ll/la/lla/lt —
    # алиасами модуля eza, y — функцией yazi, z — zoxide.
    #
    # Правило именования: всё, что про nix, начинается на n. Поэтому
    # чистка стора — ngc, а не gc: gc занят гитом и остаётся за ним.
    # =============================================================
    shellAbbrs = {
      gs = "git status";
      gc = "git commit";
      lg = "lazygit";

      # ---- nix ----
      # Через nh, а не голый nixos-rebuild. Причин три: сборка идёт с
      # прогрессом (пакет обёрнут с nix-output-monitor), после
      # переключения печатается дифф пакетов, и — главное —
      # конфигурация выбирается по hostname. Имени машины в строке нет
      # вообще, поэтому одно и то же сокращение верно и на десктопе, и
      # на ноуте: networking.hostName у них ровно desktop и laptop.
      # Прошлое поколение этих сокращений на этом и горело — там был
      # прибит гвоздями #desktop.
      #
      # Путь к флейку берётся из NH_FLAKE (задаёт programs.nh в common.nix),
      # так что всё работает из любого каталога, а не только из ~/nixos.
      # пересобрать и переключиться; не вышло напрямую — повтор через
      # hysteria (nh-switch, modules/networking.nix)
      ns = "nh-switch";
      nb = "nh os build"; # только собрать, систему не трогать
      # Три способа применить конфиг, и путать их дорого:
      #   ns  — активировать И сделать загрузочным по умолчанию
      #   nt  — активировать, но в загрузчик НЕ писать: перезагрузка
      #         вернёт прошлое поколение. Для рискованных правок.
      #   nbo — наоборот, применить со следующей загрузки, текущую
      #         сессию не трогая.
      nt = "nh os test";
      nbo = "nh os boot";
      nrb = "nh os rollback";
      # Чистка стора руками — то же, что еженедельно делает таймер
      # programs.nh.clean (modules/base.nix), только прямо сейчас.
      # Посмотреть, что удалится, не удаляя: nh clean all --dry-run.
      ngc = "nh clean all --keep 5 --keep-since 14d";
      nse = "nh search";
      # Пакет во временный шелл, без установки в систему: курсор встаёт
      # сразу после # — дописать имя и Enter.
      nsh = {
        setCursor = true;
        expansion = "nix shell nixpkgs#%";
      };
      # Обновить только llama; затем ns соберёт и применит новую версию.
      nflu = "nix flake update llama-nixpkgs --flake ${lib.escapeShellArg osConfig.programs.nh.flake}";
    };
    functions.nfu =
      let
        defaultInputs = builtins.attrNames (
          builtins.removeAttrs inputs [ "self" "llama-nixpkgs" "qmd" "seppia-nixpkgs" ]
        );
        proxy = lib.escapeShellArg "http://${osConfig.local.proxyAddress}";
      in
      ''
        if set -q argv[1]; and contains -- $argv[1] --vpn --proxy
          set -fx http_proxy ${proxy}
          set -fx https_proxy ${proxy}
          set -e argv[1]
        end
        ${pkgs.python3}/bin/python3 ${./nfu.py} ${pkgs.nix}/bin/nix \
          ${lib.escapeShellArg osConfig.programs.nh.flake} \
          ${lib.escapeShellArg (builtins.toJSON defaultInputs)} $argv
      '';
  };

  # --- умный cd: хук `z` вписывается в fish автоматически ---
  programs.zoxide = {
    enable = true;
    enableFishIntegration = true;
  };

  # --- автозагрузка окружения проекта по .envrc (use flake и т.п.) ---
  programs.direnv = {
    enable = true;
    enableFishIntegration = true;
    # Кэширует devShell из flake — без этого nix develop пересобирался бы
    # заново при каждом cd.
    nix-direnv.enable = true;
  };

  # --- ls -> eza, с иконками и статусом git прямо в листинге ---
  # Заменил lsd: eza умеет колонку git и --group-directories-first.
  # Держать оба нельзя — оба вешают свой алиас на ls.
  programs.eza = {
    enable = true;
    enableFishIntegration = true;
    icons = "auto";
    git = true;
    extraOptions = [
      "--group-directories-first"
      "--header"
    ];
  };

  # --- bat: cat с подсветкой ---
  # theme = "ansi" — тема, которая берёт цвета из ANSI-палитры терминала,
  # то есть из темы kitty, то есть из обоев. Своя тема тут не нужна.
  programs.bat = {
    enable = true;
    config = {
      theme = "ansi";
      style = "numbers,changes,header";
    };
  };

  # --- fzf: нечёткий поиск, Ctrl+R и Ctrl+T в fish ---
  programs.fzf = {
    enable = true;
    enableFishIntegration = true;
    defaultOptions = [
      "--height=45%"
      "--layout=reverse"
      "--border=rounded"
      "--info=inline"
      # --color=16: своих цветов не выдумывать, брать 16 ANSI из терминала
      "--color=16"
    ];
    # Ctrl+T: в списке только «папка/файл» вместо всего пути от /home;
    # в командную строку всё равно вставляется полный путь.
    fileWidget.options = [
      "--delimiter=/"
      "--with-nth=-2.."
    ];
  };

  # --- starship: приглашение ---
  # Все цвета заданы ИМЕНАМИ ANSI, ни одного hex — поэтому промпт едет за
  # палитрой обоев через терминал. Допустимые имена (starship их знает
  # ровно восемь + bright-варианты): black, red, green, yellow, blue,
  # purple, cyan, white. НЕ magenta — такое имя starship не понимает и
  # выбрасывает стиль целиком, без единого предупреждения.
  #
  # Встроенный шаблон starship у noctalia сознательно НЕ включён: он не
  # пишет свой файл, а вклинивается в ~/.config/starship.toml между
  # маркерами "# >>> NOCTALIA STARSHIP PALETTE >>>" (assets/templates/
  # starship/apply.sh). С HM это несовместимо — файл read-only симлинк.
  programs.starship = {
    enable = true;
    enableFishIntegration = true;

    # Transient prompt: после выполнения команды приглашение сворачивается
    # до одного "❯". Скроллбек перестаёт быть стеной из повторяющихся
    # сегментов — остаются только команды и их вывод. Пишет строчку
    # enable_transience в инициализацию fish (HM, programs/starship.nix:185).
    enableTransience = true;

    settings = {
      add_newline = true;

      # Две строки в рамке. Всё, что идёт ПОСЛЕ $fill, прижимается к
      # правому краю терминала, а промежуток затягивается точками.
      format = lib.concatStrings [
        "[╭─](blue)"
        "$os"
        "$directory"
        "$git_branch"
        "$git_state"
        "$git_status"
        "$git_metrics"
        "$nix_shell"
        "$fill"
        "$claude_model"
        "$claude_context"
        "$claude_cost"
        "$cmd_duration"
        "$status"
        "$jobs"
        "$battery"
        "$time"
        "$line_break"
        "[╰─](blue)"
        "$character"
      ];

      # Линия между левым и правым блоком.
      #
      # Цвет всей «обвязки» (рамка, точки, часы) — blue, а не bold black.
      # bold black = ANSI color8, тёмно-серый: в текущей палитре это
      # #393939 на фоне #161616, контраст 1.6:1 — не видно вообще. И это
      # свойство не конкретных обоев: color8 в ЛЮБОЙ тёмной палитре
      # останется тёмно-серым, так что «ехать за обоями» здесь значит
      # «быть невидимым всегда». blue — это color4, у noctalia он совпадает
      # со стартом градиента рамки окон в niri и с активной вкладкой kitty.
      fill = {
        symbol = "·";
        style = "blue";
      };

      # Снежинка NixOS. Дефолт — эмодзи ❄️, но она двойной ширины и
      # ломает выравнивание; берём глиф из Nerd Font (U+F313).
      os = {
        disabled = false;
        format = "[$symbol]($style)";
        style = "bold blue";
        symbols.NixOS = " ";
      };

      character = {
        success_symbol = "[❯](bold green)";
        error_symbol = "[❯](bold red)";
        vimcmd_symbol = "[❮](bold yellow)";
      };

      # Путь тусклый, корень репозитория — ярче: сразу видно, где начинается
      # проект и где я внутри него.
      directory = {
        style = "blue";
        repo_root_style = "bold blue";
        truncation_length = 3;
        truncation_symbol = "…/";
        truncate_to_repo = false;
        read_only = " 󰌾";
      };

      # Дефолтный формат — "on  master"; слово "on" лишнее, глифа достаточно.
      git_branch = {
        # ИМЕННО purple: у starship нет цвета "magenta" — неизвестное имя
        # молча отбрасывается вместе со всем стилем, ветка выходит белой.
        style = "bold purple";
        format = "[$symbol$branch]($style) ";
      };
      git_state.style = "bold red";
      git_status = {
        style = "bold yellow";
        ahead = "⇡$count";
        behind = "⇣$count";
        diverged = "⇕⇡$ahead_count⇣$behind_count";
      };

      # Сколько строк добавлено и убрано в рабочем дереве.
      git_metrics = {
        disabled = false;
        added_style = "bold green";
        deleted_style = "bold red";
        format = "([+$added]($added_style))([−$deleted]($deleted_style)) ";
      };

      # Показывать длительность только у команд дольше 2 секунд.
      cmd_duration = {
        min_time = 2000;
        style = "yellow";
        format = "[$duration]($style) ";
      };

      # Код выхода упавшей команды. По умолчанию модуль выключен.
      status = {
        disabled = false;
        symbol = "✘ ";
        style = "bold red";
        format = "[$symbol$status]($style) ";
      };

      jobs = {
        symbol = "";
        style = "bold cyan";
        format = "[$symbol$number]($style) ";
      };

      # Батарея показывается ТОЛЬКО когда пора беспокоиться: до 15% красным,
      # до 30% жёлтым, выше — молчит. Порог в display — верхняя граница,
      # поэтому список идёт по возрастанию.
      battery = {
        format = "[$symbol$percentage]($style) ";
        display = [
          {
            threshold = 15;
            style = "bold red";
          }
          {
            threshold = 30;
            style = "bold yellow";
          }
        ];
      };

      time = {
        disabled = false;
        format = "[ $time]($style)";
        time_format = "%R";
        style = "blue";
      };

      # Видеть, что сижу в nix shell / nix develop.
      nix_shell = {
        symbol = " ";
        style = "bold cyan";
        format = "via [$symbol$state]($style) ";
      };

      # Модули Claude Code (starship 1.26, включены по умолчанию): модель,
      # шкала заполнения контекста с порогами 30/60/80 и стоимость сессии.
      # Вне сессии не рисуются — у нулевого порога стоит hidden = true.
      # Эмодзи в symbol оставлены дефолтными: они точно есть в любом шрифте,
      # в отличие от глифов робота и монеты из Nerd Font.
      claude_context.gauge_width = 5;
    };
  };

  # --- tldr: короткие примеры команд вместо man ---
  # auto_update — кэш страниц качается сам и обновляется раз в неделю,
  # без него первый же `tldr tar` ругнулся бы на пустой кэш.
  programs.tealdeer = {
    enable = true;
    settings.updates.auto_update = true;
  };
}
