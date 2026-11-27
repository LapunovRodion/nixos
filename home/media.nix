{ lib, ... }:

let
  kbd = import ./keyboard-ru.nix { inherit lib; };

  # ---- зеркальные бинды mpv ----
  #
  # Плеер ловит одиночные клавиши ровно как yazi: в кириллической группе `q`
  # (выйти) и `f` (полный экран) молча не срабатывают. Зеркалить весь штатный
  # список незачем — стрелки, пробел, цифры от раскладки не зависят, — поэтому
  # здесь только те бинды, которыми реально пользуются.
  #
  # ВНИМАНИЕ: буквами дело не ограничивается. `[`/`]` (скорость), `<`/`>`
  # (плейлист), `,`/`.` (по кадру) в ЙЦУКЕН сидят на х/ъ, Б/Ю и б/ю — то есть
  # ломаются наравне с буквами и зеркалятся так же.
  #
  # Автоматики уровня tmux тут не выйдет: спросить у mpv «что висит на этой
  # клавише» нельзя, так что латинский бинд приходится ПЕРЕОБЪЯВЛЯТЬ. Команды
  # ниже списаны один в один с апстримного input.conf — он лежит в самом
  # пакете, share/doc/mpv/input.conf; правишь строку — сверяйся с ним.
  mpvKeys = {
    q = "quit";
    Q = "quit-watch-later";
    p = "cycle pause";
    f = "cycle fullscreen";
    m = "cycle mute";
    T = "cycle ontop";
    s = "screenshot";
    S = "screenshot video";
    o = "show-progress";
    i = "script-binding stats/display-stats";
    I = "script-binding stats/display-stats-toggle";
    j = "cycle sub";
    J = "cycle sub down";
    v = "cycle sub-visibility";
    z = "add sub-delay -0.1";
    Z = "add sub-delay +0.1";
    l = "ab-loop";
    L = ''cycle-values loop-file "inf" "no"'';
    "[" = "multiply speed 1/1.1";
    "]" = "multiply speed 1.1";
    "{" = "multiply speed 0.5";
    "}" = "multiply speed 2.0";
    "<" = "playlist-prev";
    ">" = "playlist-next";
    "," = "frame-back-step";
    "." = "frame-step";
  };

  # Кириллическая копия поверх латинских. Клавиши, которой нет в таблице,
  # mirrorMap не находит, и запись остаётся сама собой — дубликат с тем же
  # значением при слиянии безвреден.
  #
  # Переключение аудиодорожки (`#`) в таблицу не попадает вовсе: в ЙЦУКЕН на
  # этой позиции `№`, а решётки нет ни на одной клавише. Поэтому дописывается
  # руками, отдельной записью — латинский `#` при этом остаётся штатным.
  mpvBindings = {
    "№" = "cycle audio";
  }
  // mpvKeys
  // lib.mapAttrs' (k: v: lib.nameValuePair (kbd.mirrorMap.${k} or k) v) mpvKeys;
in
{
  # --- mpv: видеоплеер ---
  # Пакет — в systemPackages (modules/desktop.nix), здесь только конфиг:
  # ровно та же схема, что у kitty выше.
  programs.mpv = {
    enable = true;

    config = {
      # Аппаратное декодирование. Именно auto-safe, а не auto: включается
      # только на связках драйвер+кодек из белого списка (nvdec на десктопе,
      # vaapi на ноуте), на всём остальном честный софт вместо чёрного кадра
      # или артефактов. На ноуте это ещё и батарея: 4K иначе греет процессор.
      hwdec = "auto-safe";

      # Не закрывать окно на последнем кадре, а вставать на паузу: иначе
      # конец серии — это внезапно пустой рабочий стол.
      keep-open = "yes";

      # Продолжать с места остановки: при выходе по `q` позиция пишется в
      # ~/.local/state/mpv/watch_later. Досмотреть фильм в два захода без
      # этого можно только вручную отматывая.
      save-position-on-quit = true;

      # Субтитры, лежащие рядом с файлом. fuzzy — подхватывать «Movie.ru.srt»
      # к «Movie.mkv», а не только точное совпадение имени: как раз случай
      # раздач, которые качает qbittorrent.
      sub-auto = "fuzzy";
      # Порядок выбора дорожек, если их в контейнере несколько.
      slang = "rus,ru,eng,en";
      alang = "rus,ru,eng,en";

      # Тихие дорожки: до 130 %, дальше уже слышны искажения.
      volume-max = 130;

      # Скриншот (`s`) по умолчанию падает в каталог, откуда запущен mpv, —
      # то есть куда попало. Кладём к остальным картинкам, png без потерь.
      screenshot-directory = "~/Pictures";
      screenshot-format = "png";
    };

    # Латинские бинды + их кириллические зеркала, см. let выше.
    bindings = mpvBindings;
  };

  # --- монитор ресурсов (вместо glances) ---
  programs.btop = {
    enable = true;
    # Палитра от обоев: themes/noctalia.theme пишет шаблон btop — noctalia.
    # Пока файла нет, btop берёт свою.
    settings.color_theme = "noctalia";
  };

  # --- htop: список процессов, путь /nix/store/<хеш>-... скрыт (клавиша p вернёт) ---
  programs.htop = {
    enable = true;
    settings.show_program_path = 0;
  };

  # --- satty: разметка скриншота (Mod+Ctrl+S в umbriel) ---
  # Настройки здесь, а не флагами в бинде: так их подхватывает любой вызов
  # satty, в том числе руками из терминала.
  programs.satty = {
    enable = true;
    settings.general = {
      early-exit = true; # Ctrl+C / Ctrl+S — сделал и закрылся
      copy-command = "wl-copy";
      # Рядом с остальными снимками экрана.
      # Путь абсолютный: ~ satty в конфиге не раскрывает.
      output-filename = "/home/artur/Pictures/Screenshots/satty-%Y-%m-%d_%H-%M-%S.png";
    };
  };

  # Каталог для снимков. satty сам его не создаёт: на чистой машине
  # Ctrl+S в satty упал бы.
  systemd.user.tmpfiles.rules = [ "d %h/Pictures/Screenshots 0755 - - -" ];
}
