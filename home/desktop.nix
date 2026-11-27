{
  lib,
  osConfig,
  pkgs,
  ...
}:

{
  home.packages = with pkgs; [
    remmina
    basalt
  ];

  # =============================================================
  # Раскладка, в которой хоткеи не зависят от языка.
  #
  # Проблема: в кириллической группе Ctrl+ф — это Ctrl+Cyrillic_ef, и
  # приложение такой хоткей не узнаёт. GTK/Qt/Electron, префикс
  # мультиплексора (Ctrl+a) и биндинги fish/readline ломаются все разом.
  #
  # Решение: своя раскладка ru-latin, где на 3-4 уровнях лежит латиница, и
  # свой тип клавиши, включающий эти уровни по Ctrl/Alt/Super. Подробности —
  # в комментариях внутри самих файлов.
  #
  # Пересобирать системный xkeyboard-config не нужно: libxkbcommon
  # просматривает ~/.config/xkb ПЕРВЫМ, а тип подключается штатной опцией
  # custom:types (см. [input.keyboard] в umbriel/config.toml).
  # =============================================================
  xdg.configFile."xkb/types/custom".source = ./xkb/types-custom;
  xdg.configFile."xkb/symbols/ru-latin".source = ./xkb/symbols-ru-latin;

  # wayvnc — конфиг VNC-сервера, null на машинах без него (см. modules/options.nix).
  xdg.configFile."wayvnc/config" = lib.mkIf (osConfig.local.wayvncConfig != null) {
    source = osConfig.local.wayvncConfig;
  };

  # =============================================================
  # Thunar (сам пакет, плагины и утилиты — modules/desktop.nix)
  # =============================================================
  # Действия ПКМ: бэкап флешки, образ, ISO, медиа, root, хэши…
  xdg.configFile."Thunar/uca.xml".source = ./thunar/uca.xml;
  # Настройки пишутся через xfconf-query при активации: правки из
  # «Параметров» живут до следующего ребилда, потом откатываются к этим.
  xfconf.settings = {
    thunar = {
      misc-folders-first = true;
      misc-thumbnail-mode = "THUNAR_THUMBNAIL_MODE_ALWAYS"; # превью и на флешках/сети
      misc-middle-click-in-tab = true;
      misc-open-new-window-as-tab = true;
      misc-full-path-in-tab-title = true;
      misc-date-style = "THUNAR_DATE_STYLE_YYYYMMDD";
      misc-file-size-binary = true;
      misc-show-delete-action = true; # «Удалить» мимо корзины в ПКМ
      misc-directory-specific-settings = true; # вид/сортировка запоминаются для каждой папки
    };
    thunar-volman = {
      "automount-drives/enabled" = true;
      "automount-media/enabled" = true;
      "autobrowse/enabled" = true; # вставил флешку — открылось окно
    };
  };

  # GTK3-тема adw-gtk3 читает @define-color из ~/.config/gtk-3.0/noctalia.css
  # (его пишет noctalia, gtk.css с @import тоже её) — так Thunar, file-roller
  # и прочий GTK3 перекрашиваются вместе со схемой. Задаётся только gtk3:
  # gtk.theme протёк бы в gtk4.theme, а тот перезаписывает gtk-4.0/gtk.css
  # своим @import и ломает цвета noctalia для libadwaita.
  gtk = {
    enable = true;
    gtk3.theme = {
      package = pkgs.adw-gtk3;
      name = "adw-gtk3-dark";
    };
    # Без breeze-icons: пакет пропагирует их «на запасные иконки», а с ними
    # qtbase-dev, vulkan-headers и gtk3-dev — ~125 МБ ради пары редких
    # иконок, которых нет в самом Papirus (их подхватит hicolor/Adwaita).
    iconTheme = {
      package = pkgs.papirus-icon-theme.overrideAttrs {
        propagatedBuildInputs = [ pkgs.hicolor-icon-theme ];
      };
      name = "Papirus-Dark";
    };
    colorScheme = "dark";
  };

  # Тема курсоров. До этого в системе не было НИ ОДНОЙ — niri ругался
  # "error loading xcursor crosshair: no default icon", из-за чего slurp
  # (выделение области под скриншот) выглядел так, будто ничего не запустилось.
  # pointerCursor сам ставит пакет, XCURSOR_THEME/SIZE и настройки GTK.
  #
  # catppuccin-cursors собран по вариантам (latteDark, mochaDark, …), каждый
  # выход содержит ровно одну тему. Имя темы внутри пакета не совпадает с
  # именем атрибута — оно kebab-case: catppuccin-latte-dark-cursors.
  home.pointerCursor = {
    # Раньше генерация конфига включалась самим фактом объявления блока,
    # теперь home-manager это ругает как deprecated и хочет явный флаг.
    enable = true;
    package = pkgs.catppuccin-cursors.latteDark;
    name = "catppuccin-latte-dark-cursors";
    size = 24;
    gtk.enable = true;
  };

  xdg.configFile."autostart/remmina-applet.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Remmina Applet
    Hidden=true
  '';

  # Basalt: встроенный редактор по умолчанию выключен —
  # без experimental_editor клавиша `i` ничего не делает. vim_mode — vim-клавиши
  # при редактировании.
  xdg.configFile."basalt/config.toml".text = ''
    experimental_editor = true
    vim_mode = true
  '';
}
