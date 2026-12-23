{ config, pkgs, ... }:

# =============================================================
# desktop — стационарный: NVIDIA RTX 3060 Eagle 12 ГБ, три монитора
# 1920x1080, все три воткнуты в видеокарту.
#
# Гибрида здесь нет, поэтому нет ни PRIME, ни nvidia-offload, ни фокуса
# с порядком загрузки amdgpu: DRM-устройство одно, имена выходов и так
# стабильны от загрузки к загрузке.
# =============================================================

{
  imports = [ ./hardware-configuration.nix ];

  networking.hostName = "desktop";

  environment.systemPackages = [
    pkgs.wayvnc
    (pkgs.writeShellApplication {
      name = "e65-reconnect";
      runtimeInputs = [ pkgs.bluez pkgs.coreutils ];
      text = ''
        e65=AE:AD:E2:BA:FF:D5
        timeout 5s bluetoothctl power on
        # BlueZ reports an error if E65 is already disconnected.
        timeout 5s bluetoothctl disconnect "$e65" || true
        sleep 1
        if output=$(timeout 15s bluetoothctl connect "$e65" 2>&1); then
          printf '%s\n' "$output"
          exit 0
        else
          status=$?
        fi
        printf '%s\n' "$output" >&2

        if [[ $output == *br-connection-key-missing* ]]; then
          timeout 5s bluetoothctl remove "$e65"
        elif [[ $output != *"Device $e65 not available"* ]]; then
          info=$(timeout 5s bluetoothctl info "$e65" 2>&1) || exit "$status"
          [[ $info == *"Paired: no"* ]] || exit "$status"
        fi

        echo 'Переведите E65 в режим сопряжения. Ищу наушники…' >&2
        bluetoothctl --timeout 15 scan on >/dev/null
        if ! bluetoothctl --agent NoInputNoOutput --timeout 20 pair "$e65"; then
          echo 'Не удалось создать пару. Включите режим сопряжения и запустите e65-reconnect снова.' >&2
          exit 1
        fi
        timeout 5s bluetoothctl trust "$e65"
        timeout 15s bluetoothctl connect "$e65"
      '';
    })
  ];

  # 5900 — wayvnc (см. hosts/desktop/umbriel.toml). Открыт для всей локалки,
  # не только для tailscale0: через Tailscale картинка сильно лагала
  # (WireGuard-туннель добавляет задержку/накладные расходы поверх и так
  # небыстрого RFB-протокола), в локальной сети должно быть заметно
  # плавнее. Tailscale не отключаем — просто вторым путём, для
  # подключения не из дома, порт остаётся доступен и через него.
  # Без пароля (enable_auth=false в wayvnc-config) — осознанный выбор:
  # риск приемлем для доверенной домашней сети.
  networking.firewall.allowedTCPPorts = [ 5900 ];

  # Второй SSD (WDC WDS250G2B0A, 233 ГБ) — хранилище отдельно от системного диска.
  # nofail: если диск отвалится, машина всё равно должна загрузиться.
  fileSystems."/home/artur/ssd2" = {
    device = "/dev/disk/by-uuid/4f4782d2-079a-44a6-a45c-a5e9b3890d66";
    fsType = "btrfs";
    options = [
      "compress=zstd"
      "nofail"
    ];
  };
  # Корень свежей btrfs принадлежит root, а у btrfs нет mount-опции uid= —
  # владельца корня отдаём artur'у после монтирования (не рекурсивно).
  # Не через tmpfiles: тот не ходит по пути /home/artur (artur) → ssd2 (root).
  systemd.services.ssd2-owner = {
    wantedBy = [ "multi-user.target" ];
    unitConfig.RequiresMountsFor = "/home/artur/ssd2";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = "${pkgs.coreutils}/bin/chown artur:users /home/artur/ssd2";
  };

  # ЗАПОЛНИТЬ при установке: ставится равным версии NixOS, с которой машина
  # установлена, и после этого не меняется никогда.
  system.stateVersion = "26.05";

  # ---------------------------------------------------------------
  # NVIDIA (RTX 3060, GA106 «Ampere») — драйвер для игр (Steam).
  # ---------------------------------------------------------------
  hardware.graphics.enable = true;
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia = {
    # Обязателен для Wayland: без nvidia_drm.modeset=1 композитор не запустится.
    modesetting.enable = true;
    # Открытый модуль ядра поддерживается начиная с Turing; Ampere подходит.
    open = true;
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
    # Стационару не нужны ни runtime-PM видеокарты, ни восстановление
    # VRAM после suspend — это про ноутбучные сценарии.
    powerManagement.enable = false;
  };

  # ---- Чем эта машина отличается (см. modules/options.nix) ----
  local = {
    # Сняты с живой машины (тогда — `niri msg outputs`). Единственный DisplayPort
    # определился как DP-2, DP-1 не существует — на угаданном имени виджеты
    # рабочего стола не появлялись нигде, потому что вешать их было не на что.
    # Те же имена стоят в ./umbriel.toml.
    #
    # Главный — центральный Dell P2214H: на нём часы, погода, sysmon и орб.
    primaryOutput = "DP-2";
    # Порядок слева направо: Acer, Dell, Samsung.
    # 2026-08-13: кабели Acer/Samsung физически переткнуты между портами
    # видеокарты, имена HDMI-A-1/HDMI-A-2 поменялись местами (см. ./umbriel.toml).
    outputs = [
      "HDMI-A-1"
      "DP-2"
      "HDMI-A-2"
    ];
    # 1920x1080 при scale 1 → логический размер равен физическому.
    screen = {
      width = 1920;
      height = 1080;
    };
    # Обычная плотность — уведомления и OSD заводского размера.
    notificationScale = 1.0;
    osdScale = 1.0;
    hasBattery = false;
    # Имя каталога профиля — из ~/.config/zen/profiles.ini.
    zenProfileDir = "zroyjfew.Default Profile";
    umbrielOutputs = ./umbriel.toml;
    wayvncConfig = ./wayvnc-config;
  };
}
