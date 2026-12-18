{
  config,
  inputs,
  pkgs,
  ...
}:

# =============================================================
# laptop — ASUS ROG Zephyrus G14 GA403UU.
# Гибрид: AMD iGPU (Radeon 780M, на нём матрица) + NVIDIA RTX 4050 (dGPU).
# Панель 2880x1800, scale 1.75 → логические 1645x1029.
# =============================================================

{
  # dev.nix подключён только здесь: контейнеры нужны на рабочей машине,
  # на desktop им делать нечего. Выключается флагом local.dev.* ниже.
  imports = [
    ./hardware-configuration.nix
    ../../modules/dev.nix
    inputs.edgepad.nixosModules.default
  ];

  networking.hostName = "laptop";

  services.edgepad.enable = true;
  home-manager.users.artur = {
    imports = [ inputs.edgepad.homeManagerModules.default ];
    services.edgepad = {
      enable = true;
      sliders = [
        {
          zone = "left";
          up = [ "${pkgs.wireplumber}/bin/wpctl" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%+" "-l" "1.0" ];
          down = [ "${pkgs.wireplumber}/bin/wpctl" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%-" ];
        }
        {
          zone = "right";
          up = [ "${pkgs.brightnessctl}/bin/brightnessctl" "--class=backlight" "set" "+5%" ];
          down = [ "${pkgs.brightnessctl}/bin/brightnessctl" "--class=backlight" "set" "5%-" ];
        }
      ];
      gestures = [
        {
          zone = "left";
          direction = "tap";
          action = [ "${pkgs.wireplumber}/bin/wpctl" "set-mute" "@DEFAULT_AUDIO_SINK@" "toggle" ];
        }
      ];
    };
  };

  environment.systemPackages = [
    # Разбор расхода батареи: sudo powertop (или --csv=файл для отчёта).
    pkgs.powertop
  ];

  # powertop --auto-tune при загрузке: runtime PM для PCI (Wi-Fi, NVMe и
  # др.), power_save аудиокодека, без NMI watchdog. Без этого ~25 устройств
  # не засыпали никогда. Включает и USB-autosuspend — в том числе для
  # встроенной клавиатуры ASUS (ITE 8910); если начнёт терять первое
  # нажатие, исключить её udev-правилом (пример в описании postStart).
  powerManagement.powertop.enable = true;

  # Первая установка была на 26.05 — значение не меняется никогда,
  # оно фиксирует семантику дефолтов, а не версию системы.
  system.stateVersion = "26.05";

  # amdgpu грузится из initrd — ДО nvidia. Иначе два DRM-устройства гибрида
  # (amdgpu + nvidia) регистрируются в гонке, и minor'ы меняются местами от
  # загруза к загрузу: встроенная матрица зовётся то eDP-1, то eDP-2
  # (а подсветка — то amdgpu_bl1, то amdgpu_bl2). Всё, что привязано к имени
  # выхода, при этом отваливается — так пропали виджеты рабочего стола
  # noctalia, прибитые к eDP-2. Матрица физически на amdgpu (0000:65:00.0),
  # поэтому фиксируем его первым: панель всегда eDP-1.
  # Список сливается с пустым boot.initrd.kernelModules из hardware-configuration.nix.
  boot.initrd.kernelModules = [ "amdgpu" ];

  # ---------------------------------------------------------------
  # NVIDIA (RTX 4050, dGPU) — драйвер для игр.
  # PRIME offload: дисплей на amdgpu, NVIDIA просыпается под нагрузку/`nvidia-offload`.
  # ---------------------------------------------------------------
  hardware.graphics.enable = true;
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia = {
    modesetting.enable = true;
    open = true; # открытый модуль ядра — ок для RTX 40xx (Ada)
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
    powerManagement.enable = true; # корректные suspend/resume + runtime-PM dGPU
    prime = {
      offload.enable = true;
      offload.enableOffloadCmd = true; # обёртка `nvidia-offload <app>`
      amdgpuBusId = "PCI:101:0:0"; # AMD iGPU  (0000:65:00.0)
      nvidiaBusId = "PCI:1:0:0"; # NVIDIA    (0000:01:00.0)
    };
  };

  # dGPU спит (Runtime D3, fine-grained — драйвер включает сам), пока её
  # не позовут: `nvidia-offload <программа>`, в Steam — параметр запуска
  # `nvidia-offload %command%`. Замер 2026-10-14: её будил Zen — аппаратное
  # декодирование видео шло через nvidia-vaapi-driver. VA-API прибит к
  # iGPU: radeonsi и render-узел AMD (by-path — номера renderD* не
  # гарантированы). Проверка, спит ли: cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status
  # (nvidia-smi для этого не годится — сам её будит).
  #
  # Umbriel (wlroots) — только на iGPU. Иначе он поднимает второй рендерер
  # на NVIDIA, держит /dev/nvidia* открытыми, и dGPU не спит никогда (замер
  # 2026-10-15: 300 из 300 с активна). Цена: HDMI ноута разведён на NVIDIA
  # и под Umbriel не работает — внешний монитор только через USB-C/DP.
  # Путь — своя udev-ссылка: by-path содержит «:», а это разделитель
  # списка в WLR_DRM_DEVICES; номера cardN между загрузами не гарантированы.
  services.udev.extraRules = ''
    SUBSYSTEM=="drm", KERNEL=="card[0-9]*", KERNELS=="0000:65:00.0", SYMLINK+="dri/igpu"
  '';
  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "radeonsi";
    MOZ_DRM_DEVICE = "/dev/dri/by-path/pci-0000:65:00.0-render";
    WLR_DRM_DEVICES = "/dev/dri/igpu";
  };

  # ---- Чем эта машина отличается (см. modules/options.nix) ----
  local = {
    primaryOutput = "eDP-1";
    outputs = [ "eDP-1" ];
    # Панель 2880x1800 при scale 1.75. Все координаты виджетов —
    # в ЛОГИЧЕСКИХ пикселях, поэтому здесь размер после деления.
    screen = {
      width = 1645;
      height = 1029;
    };
    # На этой плотности заводской размер великоват. Значения разные:
    # уведомления читаются с расстояния, OSD мелькает под рукой.
    notificationScale = 0.95;
    osdScale = 0.7;
    hasBattery = true;
    zenProfileDir = "vkvdhp86.Default Profile";
    umbrielOutputs = ./umbriel.toml;

    # Окружение разработки (см. modules/dev.nix). Выставить в false и
    # сделать switch — podman уйдёт из системы.
    dev.containers.enable = true;
  };
}
