{ lib, pkgs, ... }:

let
  asciieye = pkgs.callPackage ./asciieye/package.nix { };
  kittyShell = pkgs.writeShellApplication {
    # kitty включает интеграцию fish по имени исполняемого файла shell.
    # Обёртка не добавляется в PATH: только kitty запускает её по полному пути.
    name = "fish";
    text = ''
      exec ${lib.getExe pkgs.bash} ${./asciieye/launcher.sh} ${lib.getExe asciieye} ${lib.getExe pkgs.fish} "$@"
    '';
  };
in
{
  # --- kitty ---
  programs.kitty = {
    enable = true;

    # Только обычный запуск: kitty -e <команда> не использует этот shell.
    settings.shell = lib.getExe kittyShell;
    environment = {
      KITTY_ASCIIEYE_THEME = "violet";
      KITTY_ASCIIEYE_SCALE = "0.8";
    };

    # Вариант Mono, и это не косметика: у сборок Nerd Fonts именно в нём
    # иконочные глифы ужаты до ОДИНАРНОЙ ширины ячейки. В обычном
    # «JetBrainsMono Nerd Font» они двойные и разъезжаются по сетке в
    # любом TUI. Та же причина, по которой у стоявшего здесь раньше
    # Lyth Mono брался вариант Term.
    #
    # Nerd-глифы вшиты, поэтому ни symbol_map, ни запасного шрифта не
    # нужно. Лигатуры у JetBrains есть — значит disable_ligatures ниже
    # не висит впустую.
    #
    # Шрифт шире Iosevka, из которой собран Lyth: на 13 pt в окно
    # помещается заметно меньше колонок, чем помещалось на 11.5.
    font = {
      name = "JetBrainsMono Nerd Font Mono";
      size = 13;
    };

    settings = {
      # Рамку и тень рисует композитор, свои декорации не нужны.
      hide_window_decorations = "yes";
      window_padding_width = 14;
      # Когда окно в терминале одно (обычный случай — разделением занят
      # композитор), воздуха можно дать больше. На сплиты продолжает
      # действовать window_padding_width выше.
      single_window_padding_width = 20;
      confirm_os_window_close = 0;

      # Прозрачности НЕТ НИГДЕ, и 1.0 стоит явно.
      #
      # Раньше здесь было то же 1.0, но по другой причине: прозрачность
      # целиком отдавалась niri (window-rule по app-id kitty, opacity
      # 0.92), а два коэффициента иначе перемножались бы. Теперь и та
      # window-rule снята — при 0.92 поверх светлых обоев фон терминала
      # на две трети состоял из обоев, и никакой чернотой темы это не
      # пробивалось. Замеры и разбор — в git-истории home/niri/config.kdl, на месте
      # снятого правила.
      #
      # background_blur включать бессмысленно при любом раскладе: он
      # требует протокола блюра от композитора, а у niri его нет.
      background_opacity = "1.0";
      # Оставлено, чтобы прозрачность можно было попробовать на живую
      # (kitty @ set-background-opacity), не пересобирая систему.
      dynamic_background_opacity = "yes";

      # Фон — вертикальный градиент, темнее сверху. Настройки «градиент»
      # у kitty нет, есть только картинка; её рисует post_hook шаблона
      # темы (home/kitty/gradient.sh) из цветов текущей палитры.
      #
      # ПУТЬ — ГЛОБ, И ЭТО НЕ УКРАШЕНИЕ. kitty подменяет фоновую картинку
      # на релоаде, только если изменилась строка пути (boss.py:989), а
      # глоб раскрывается при разборе конфига (options/utils.py:876).
      # Поэтому скрипт пишет файл с новым именем при каждой смене палитры
      # — иначе фон остался бы от прежних обоев. Подробности — в скрипте.
      #
      # Если каталог пуст (чистая машина до первого применения темы) —
      # kitty просто заливает фон цветом background из темы, который
      # совпадает с серединой градиента.
      background_image = "~/.config/kitty/backgrounds/*.png";
      background_image_layout = "scaled";
      # Без интерполяции на растяжении 512 px по высоте до высоты экрана
      # видны ступеньки.
      background_image_linear = "yes";
      # Гасить картинку нечем: она уже нарисована цветами палитры.
      background_tint = "0.0";
      background_tint_gaps = "0.0";

      # Табы: скошенный powerline вместо заводских прямоугольников.
      # Панель появляется от двух табов (tab_bar_min_tabs по умолчанию 2).
      tab_bar_edge = "top";
      tab_bar_style = "powerline";
      tab_powerline_style = "slanted";
      active_tab_font_style = "bold";
      # Поля панели табов (в pt): первое — от края окна, второе — до
      # содержимого. Панель перестаёт быть приклеенной к тексту.
      tab_bar_margin_height = "6.0 6.0";
      tab_bar_margin_width = "8.0";
      tab_bar_align = "center";
      # Номер таба перед заголовком: по нему же переключение (Ctrl+Shift+N).
      tab_title_template = "{index}  {title}";

      # Шлейф за курсором (kitty 0.47). Значение — порог в МИЛЛИСЕКУНДАХ:
      # шлейф рисуется только за курсором, простоявшим дольше порога,
      # иначе он тянулся бы за каждой перерисовкой TUI.
      cursor_trail = 3;
      cursor_trail_start_threshold = 2;
      cursor_shape = "beam";
      # Шлейф гаснет быстрее заводского (0.1 0.4): меньше «мыла» при
      # быстром движении по строке.
      cursor_trail_decay = "0.05 0.3";
      # Мигание с плавным затуханием, а не рубленое вкл/выкл.
      cursor_blink_interval = "0.6 ease-in-out";
      cursor_stop_blinking_after = "12.0";
      # В неактивном сплите курсор — контур: видно, где он, но глаз не тянет.
      cursor_shape_unfocused = "hollow";

      # Лигатуры нужны, но под курсором разъезжаются — там показываем раздельно.
      disable_ligatures = "cursor";

      # Скроллбар (kitty 0.48). Показывается при наведении на правый край,
      # чтобы не отъедать колонку постоянно. Ширина и радиус — в ширинах
      # ячейки, радиус обязан быть меньше ширины. Трек невидимый: нужна
      # только сама ручка.
      scrollbar = "hovered";
      scrollbar_width = "0.4";
      scrollbar_radius = "0.2";
      scrollbar_gap = "0.15";
      scrollbar_handle_color = "selection_background";
      scrollbar_handle_opacity = "0.7";
      scrollbar_track_opacity = "0.0";

      # Указатель мыши убирается сразу, как начал печатать (отрицательное
      # значение именно это и означает), а не через 3 секунды.
      mouse_hide_wait = "-1.0";
      # Текст в неактивном сплите чуть тусклее — видно, где фокус.
      inactive_text_alpha = "0.9";

      scrollback_lines = 20000;
      enable_audio_bell = "no";
      # Звонок выключен, поэтому единственный сигнал — короткая вспышка.
      visual_bell_duration = "0.12 ease-out";
    };

    # Палитра от noctalia. Путь ОБЯЗАН быть абсолютным.
    # Относительный include kitty резолвит относительно каталога САМОГО
    # конфига (lib/kitty/kitty/conf/utils.py:372), а конфиг теперь лежит
    # в /nix/store — тема бы не нашлась, и цвета молча съехали бы на
    # дефолтные. expanduser в путях include поддерживается (там же, 295),
    # поэтому "~" работает.
    extraConfig = ''
      # Здесь стояли три modify_font: cell_height 110% ради межстрочного
      # воздуха на 11.5 pt и две правки подчёркивания. Сняты вместе со
      # сменой шрифта: на 13 pt воздуха хватает и так (110% сверху съедали
      # бы заметную долю строк на 1080p), а числа для подчёркивания
      # ставились под метрики Lyth и к JetBrains отношения не имеют —
      # пусть шрифт считает их сам.
      #
      # Гамма и добавочный контраст при наложении глифов на фон. На Linux
      # заводское — «1.0 0»; второе число поднято, потому что светлый текст
      # на почти чёрном фоне заводскими настройками выходит тонковатым.
      text_composition_strategy 1.0 12

      include ~/.config/kitty/themes/noctalia.conf
    '';
  };

  # ЗАТРАВОЧНАЯ картинка для glob'а background_image. Нужна ровно для
  # одного случая: каталог backgrounds пуст — чистая машина до первого
  # применения темы, или тема снята. Без неё kitty при КАЖДОМ запуске
  # печатает в stderr питоновский traceback (проверено):
  #   Failed to convert image at .../backgrounds/*.png to bitmap
  #   FileNotFoundError: ... '.../backgrounds/*.png'
  # Не смертельно, но шумно, и мусорит в выводе скриптов.
  #
  # Имя выбрано так, чтобы файл сортировался ПОСЛЕ сгенерированных
  # bg-<hex>.png ('s' > 'f'): kitty показывает ПЕРВУЮ картинку из
  # раскрытого glob'а, значит настоящая всегда перебивает затравку.
  # Уборку в gradient.sh затравка переживает: home-manager кладёт сюда
  # симлинк, а find там стоит на -type f.
  #
  # Цвета нейтральные, не из палитры: на этом этапе палитры ещё нет.
  # Параметры magick — те же, что в gradient.sh.
  xdg.configFile."kitty/backgrounds/bg-seed.png".source = pkgs.runCommand "kitty-bg-seed.png" { } ''
    ${pkgs.imagemagick}/bin/magick -size 256x512 'gradient:#060607-#111214' \
      -attenuate 0.03 +noise Gaussian -depth 8 png:"$out"
  '';
}
