{
  config,
  lib,
  pkgs,
  ...
}:

{
  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  # Без лимита /boot (1 ГБ) копит ядра и initrd всех поколений. 10 записей
  # в меню — откатиться есть куда, а раздел не переполнится.
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;

  # Use latest kernel.
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # Телефон как вебка: scrcpy пишет камеру в /dev/video9 (см. «Связь с
  # телефоном»). exclusive_caps=1 — иначе браузеры не видят устройство.
  boot.extraModulePackages = [ config.boot.kernelPackages.v4l2loopback ];
  boot.kernelModules = [ "v4l2loopback" ];
  boot.extraModprobeConfig = ''
    options v4l2loopback video_nr=9 card_label="Phone" exclusive_caps=1
  '';

  # zswap — сжатый кеш страниц ПЕРЕД свопом на диске: страница сначала
  # жмётся zstd и остаётся в RAM, и только вытесненное из этого пула
  # уезжает на диск по-настоящему.
  #
  # Зачем: на стационаре в свопе стабильно висело ~6 ГБ при 15 ГБ RAM
  # (Steam, zen с десятком процессов, electron-приложения, claude), и
  # /proc/pressure/io показывал `full avg300=8.49` — система целиком
  # стояла на диске 8.5% времени. Проявлялось это как секундные паузы на
  # холодном старте приложений: нажатие Mod+T и терминал через три
  # секунды. Разжать страницу из RAM на порядки дешевле, чем прочитать
  # её с диска.
  #
  # max_pool_percent=20 — потолок пула, доля физической RAM. Заводские
  # 20 и есть, пишем явно, чтобы цифра была на виду при подкрутке.
  #
  # Ядерные параметры, поэтому применяются ТОЛЬКО ПОСЛЕ ПЕРЕЗАГРУЗКИ,
  # одного nixos-rebuild switch мало. Проверка после неё:
  #   cat /sys/module/zswap/parameters/enabled   → Y
  boot.kernelParams = [
    "zswap.enabled=1"
    "zswap.compressor=zstd"
    "zswap.zpool=zsmalloc"
    "zswap.max_pool_percent=20"
  ];

  # Set your time zone.
  time.timeZone = "Europe/Minsk";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  # Раскладка — в home/umbriel/config.toml ([input.keyboard]),
  # services.xserver.xkb под Wayland-композитором никто не читает.

  # Define a user account. Don't forget to set a password with 'passwd'.
  users.users."artur" = {
    isNormalUser = true;
    description = "artur";
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
    shell = pkgs.fish; # логин-шелл fish (Batch 2)
    # Кому можно по SSH. Пароль выключен (см. services.openssh внизу), так
    # что это единственный вход — и он в git, а не в ~/.ssh/authorized_keys,
    # который на новой машине пришлось бы заводить руками. Файл sshd по-прежнему
    # читает, но источник правды — здесь; новую машину дописывать сюда.
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMbdnhp9h+DnqjB1n/Q9Em5T3usUkzUxpZyL/gk9FZYR artur@nixos"
    ];
  };

  # fish на системном уровне: регистрирует /etc/shells + vendor-completions.
  # Пользовательский конфиг fish — в home/shell.nix.
  programs.fish.enable = true;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # Оверлеев нет. claude-code берётся из основного nixpkgs как есть: отдельный
  # вход nixpkgs-cc и подмена манифеста сняты 2026-09-26, когда nixpkgs догнал
  # ту же версию (2.1.280). xwayland-satellite из main (фикс меню Steam,
  # PR #494) снят 2026-10-08 — фикс вошёл в 0.8.3, она уже в nixpkgs.
  # Если что-то из этого снова понадобится — вернуть можно из git-истории.

  # ---------------------------------------------------------------
  # Nix: flakes и кэш noctalia
  # ---------------------------------------------------------------
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    # Одинаковые файлы в сторе схлопываются в хардлинки прямо при сборке.
    auto-optimise-store = true;
    # Скачивание при обновлении: соединений к кэшу (дефолт 25) и путей,
    # которые качаются одновременно (дефолт 16). Второе без первого не
    # разгонится: все загрузки делят один пул соединений.
    http-connections = 50;
    max-substitution-jobs = 32;
  };

  # nh — обёртка над nix: ребилд с прогрессом и диффом пакетов, чистка стора.
  # Модулем, а не пакетом: он же задаёт NH_FLAKE (путь к флейку, чтобы
  # `nh os switch` работал из любого каталога) и еженедельную чистку.
  #
  # Чистка заменила nix.gc: без неё стор за месяц дорос до 81 ГБ при
  # закрытии текущей системы в 21.8 ГБ — каждая ревизия nixpkgs тянет своё
  # закрытие, а поколения копились. nh clean all, в отличие от nix.gc, берёт
  # ещё пользовательские профили и gcroots (direnv, result-ссылки).
  # --keep 5 --keep-since 14d: откатиться есть куда, дубли не растут.
  programs.nh = {
    enable = true;
    flake = "/home/artur/nixos";
    clean = {
      enable = true;
      dates = "weekly";
      extraArgs = "--keep 5 --keep-since 14d";
    };
  };

  environment.systemPackages = with pkgs; [
    git
    wget
    fd # быстрый find; его же берут telescope и yazi, если есть
    uv # python-тулчейн и раннер (uvx) для проектов
    # npx для MCP-сервера REA (см. flake.nix): claude-code свой node наружу
    # не отдаёт.
    nodejs # текущая LTS из nixpkgs (24), без прибитой мажорной
    gh # github-cli
    lazygit
    ripgrep # уже подтягивался как зависимость — теперь объявлен явно
    ouch
    # архиватор «одной командой»; им же живёт плагин ouch.yazi
    # (превью содержимого архивов и упаковка по C) — см. home/yazi/default.nix
    tig # TUI для истории git
    glow # рендер markdown в терминале
    nix-tree
    # ---- Чистка диска ----
    # ncdu — TUI-обход каталогов по размеру, удаление клавишей `d`.
    #   Домашка: `ncdu ~`, вся система: `sudo ncdu / --exclude /nix`.
    ncdu
    # disktree — GUI-treemap: пометить → просмотреть → удалить (в корзину).
    #   `disktree` — домашка, `disktree --disk` — весь диск.
    disktree
  ];

  # command-not-found в fish: набрал неизвестную команду — подсказал пакет.
  # Базу собирает апстрим nix-index-database раз в неделю (вход во flake.nix,
  # модуль подключён в mkHost), руками `nix-index` запускать не нужно.
  # comma: `, cowsay hi` — запустить программу из nixpkgs, не устанавливая.
  programs.nix-index.enable = true;
  programs.nix-index-database.comma.enable = true;
  # Штатный command-not-found ходит в базу channels, которых при flake-подходе
  # нет, — он тут нерабочий. Плюс модуль nix-index на него ругается assert'ом.
  programs.command-not-found.enable = false;

  # TRIM для SSD раз в неделю. Без него контроллер со временем пишет
  # медленнее: он не знает, какие блоки файловая система уже освободила.
  services.fstrim.enable = true;

  # Обновления прошивок через LVFS: BIOS/EC ноутбука, SSD, док-станции.
  # Ничего не ставит сам — смотреть и применять руками:
  #   fwupdmgr refresh && fwupdmgr get-updates && fwupdmgr update
  services.fwupd.enable = true;

  # udisks2 — демон, который умеет монтировать съёмные носители БЕЗ sudo:
  # разрешение выдаётся через polkit локальной сессии. Даёт команду udisksctl
  # и точки монтирования в /run/media/artur/<метка>.
  # Сам по себе он ничего не монтирует автоматически — монтирование руками
  # из yazi (плагин mount, см. home/yazi/default.nix, клавиша M).
  services.udisks2.enable = true;

  # ---------------------------------------------------------------
  # nix-ld — динамический линковщик-заглушка для generic-бинарников
  # ---------------------------------------------------------------
  # Без него /lib64/ld-linux-x86-64.so.2 указывает на stub-ld, который просто
  # печатает ошибку вместо запуска. Ломает конкретно pressure-vessel
  # (контейнер Steam Linux Runtime, который umu/Proton поднимает поверх уже
  # существующей FHS-песочницы Lutris) — сторонние Windows-установщики через
  # Proton падают на инициализации этого вложенного контейнера с "Could not
  # start dynamically linked executable". С nix-ld он получает нормальный
  # ld.so и работает как на обычном дистрибутиве.
  programs.nix-ld.enable = true;
}
