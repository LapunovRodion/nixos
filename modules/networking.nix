{
  config,
  inputs,
  pkgs,
  ...
}:

let

  # ---------------------------------------------------------------
  # vpn — состояние туннеля (сам клиент hysteria — в блоке «3» ниже)
  # ---------------------------------------------------------------
  # Сервер один, выбирать нечего: команда только показывает, работает ли
  # туннель и с какой задержкой, и умеет его перезапустить. Прошлые версии
  # умели перебирать серверы и переключаться между ними сами — от этого
  # было больше путаницы, чем пользы, поэтому всё убрано.
  proxyAddr = config.local.proxyAddress;
  # Проверяем не «поднялся ли туннель», а достижимость того, ради чего он
  # заведён. Любой HTTP-ответ = успех (на / прилетает 404): важен факт
  # ответа, а не код.
  realUrl = "https://api.anthropic.com/";

  vpn = pkgs.writeShellApplication {
    name = "vpn";
    runtimeInputs = with pkgs; [
      curl
      systemd
      coreutils
      gawk
    ];
    text = ''
      unit=hysteria-client

      # Состояние = юнит жив И через прокси реально ходит трафик. Локальный
      # порт 3128 hysteria открывает только после успешного хендшейка,
      # поэтому ответ через него и есть доказательство живого туннеля.
      status() {
        local state out code time ip
        state=$(systemctl is-active "$unit" || true)
        if [ "$state" != active ]; then
          echo "✗ сервис $unit: $state — посмотри: systemctl status $unit"
          return 1
        fi

        if ! out=$(curl -sS -m 15 -x "http://${proxyAddr}" -o /dev/null \
                     -w '%{http_code} %{time_total}' "${realUrl}" 2>&1); then
          echo "✗ туннель не отвечает: $out"
          return 1
        fi
        read -r code time <<< "$out"
        # 403 отдаёт региональная блокировка Anthropic: канал есть, но claude
        # через него не пойдёт. Без этой строки «работает, а claude нет» —
        # загадка.
        if [ "$code" = 403 ]; then
          echo "✗ Anthropic блокирует этот адрес (403) — claude работать не будет"
        else
          echo "● работает — $unit, ${proxyAddr}"
        fi
        echo "  пинг: $(awk -v t="$time" 'BEGIN { printf "%.0f", t * 1000 }') мс (api.anthropic.com → $code)"
        ip=$(curl -sS -m 10 -x "http://${proxyAddr}" https://api.ipify.org 2>/dev/null || echo "?")
        echo "  адрес: $ip"
        [ "$code" != 403 ]
      }

      restart() {
        # sudo, а не голый systemctl: агента polkit в сессии (Umbriel) нет,
        # и запрос прав упёрся бы в «Interactive authentication required».
        sudo systemctl restart "$unit"
        echo -n "перезапускаю"
        # Хендшейк укладывается в штатный таймаут hysteria (20 с); ждём 25.
        for _ in $(seq 25); do
          if curl -sS -m 3 -o /dev/null -x "http://${proxyAddr}" "${realUrl}"; then
            break
          fi
          echo -n "."
          sleep 1
        done
        echo
        status
      }

      case "''${1:-}" in
        ""|st|status) status ;;
        restart) restart ;;
        -h|--help|help)
          echo "vpn            работает ли туннель, пинг и внешний адрес"
          echo "vpn restart    перезапустить hysteria-client (спросит пароль)"
          ;;
        *) echo "не знаю команду: $1 (см. vpn -h)" >&2; exit 1 ;;
      esac
    '';
  };

  # `nh-switch` (сокращение ns) — nh os switch, а если упал (обычно таймаут
  # cache.nixos.org) — повтор через hysteria. Качает не nh, а nix-daemon,
  # поэтому прокси ему даётся временным drop-in в /run и снимается после
  # повтора, чем бы тот ни кончился. Клиентский nix (входы флейка) получает
  # прокси переменными. Повтор — на ЛЮБОЙ провал: ошибка в конфиге просто
  # упадёт второй раз, это быстро.
  # `ns --vpn` — сразу через hysteria. Нужен, когда напрямую не падает, а
  # ползёт: Fastly бывает зажат до ~120 КБ/с на всё, и тогда ни таймаута,
  # ни повтора не будет.
  nhSwitch = pkgs.writeShellApplication {
    name = "nh-switch";
    runtimeInputs = [
      config.programs.nh.package
    ]
    ++ (with pkgs; [
      curl
      coreutils
    ]);
    text = ''
      if [ "''${1:-}" = --vpn ]; then
        shift
      else
        nh os switch "$@" && exit 0
        echo "nh-switch: напрямую не вышло — повтор через hysteria (${proxyAddr})" >&2
      fi

      if ! curl -sS -m 10 -o /dev/null -x "http://${proxyAddr}" https://cache.nixos.org/nix-cache-info; then
        echo "nh-switch: через hysteria кэш недоступен (см. vpn)" >&2
        exit 1
      fi

      dropin=/run/systemd/system/nix-daemon.service.d/hysteria-proxy.conf
      restart_daemon() { sudo systemctl daemon-reload && sudo systemctl restart nix-daemon; }
      cleanup() { sudo rm -f "$dropin"; restart_daemon; }
      trap cleanup EXIT

      sudo mkdir -p "$(dirname "$dropin")"
      printf '[Service]\nEnvironment="http_proxy=http://%s" "https_proxy=http://%s"\n' \
        "${proxyAddr}" "${proxyAddr}" | sudo tee "$dropin" >/dev/null
      restart_daemon

      http_proxy="http://${proxyAddr}" https_proxy="http://${proxyAddr}" nh os switch "$@"
    '';
  };
in
{
  # Enable networking
  networking.networkmanager.enable = true;

  # ---------------------------------------------------------------
  # 3. Hysteria (VPN-клиент, http-прокси на 3128)
  # ---------------------------------------------------------------
  # Конфиг с ключом сервера — секрет, поэтому лежит в репозитории
  # ЗАШИФРОВАННЫМ (secrets/hysteria-client.age, agenix) и расшифровывается
  # при активации системы приватным ключом хоста (/etc/ssh/ssh_host_ed25519_key).
  # path задан явно: юнит и сам hysteria продолжают видеть привычный
  # /etc/hysteria/client.yaml, только теперь это симлинк в /run/agenix.
  # Получатели (кто может расшифровать) перечислены в secrets/secrets.nix;
  # после добавления новой машины — `agenix -r` и коммит.
  # Сменить сервер: `agenix -e hysteria-client.age` из каталога secrets/.
  age.secrets.hysteria-client = {
    file = ../secrets/hysteria-client.age;
    path = "/etc/hysteria/client.yaml";
    mode = "0400";
  };

  # Сервер один и перебора нет: юнит просто держит клиент живым, а жив ли
  # туннель на самом деле — показывает команда `vpn` (см. let выше).
  systemd.services.hysteria-client = {
    description = "Hysteria 2 client";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.hysteria}/bin/hysteria client -c ${config.age.secrets.hysteria-client.path}";
      Restart = "on-failure";
      RestartSec = 5;
      CapabilityBoundingSet = [
        "CAP_NET_ADMIN"
        "CAP_NET_BIND_SERVICE"
      ];
      AmbientCapabilities = [
        "CAP_NET_ADMIN"
        "CAP_NET_BIND_SERVICE"
      ];
    };
  };

  environment.systemPackages = with pkgs; [
    hysteria
    vpn # `vpn` — статус и пинг, `vpn restart` — перезапуск; см. let выше
    nhSwitch # `nh-switch` (ns) — switch с повтором через hysteria; см. let выше
    # lazyssh — TUI-менеджер SSH-хостов, читает/пишет ~/.ssh/config
    lazyssh
    # agenix — CLI для работы с секретами: `agenix -e <файл>.age` править,
    # `agenix -r` перешифровать на всех получателей из secrets/secrets.nix.
    # Запускать ИЗ каталога secrets/ — он ищет secrets.nix рядом.
    inputs.agenix.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  # ---------------------------------------------------------------
  # 5. Syncthing — синхронизация хранилища Obsidian
  # ---------------------------------------------------------------
  # Работает от пользователя artur, иначе права на ~/Obsidian будут root'овые.
  # Web-UI: http://127.0.0.1:8384 — наружу не открыт намеренно,
  # с другой машины удобнее пробросить: ssh -L 8384:127.0.0.1:8384 artur@<host>
  services.syncthing = {
    enable = true;
    user = "artur";
    group = "users";
    dataDir = "/home/artur";
    configDir = "/home/artur/.config/syncthing";
    openDefaultPorts = true; # 22000/tcp+udp (обмен), 21027/udp (обнаружение)
    overrideDevices = false;
    overrideFolders = false;
    settings.devices.docker = {
      id = "QV3VN6J-R2KOTQW-N4FRVDA-ZJEABJI-63PKS36-6526LRN-HXOD3W6-NAMMQQB";
      addresses = [
        "tcp://100.103.48.32:22000"
        "dynamic"
      ];
    };
    settings.folders."pi-memory" = {
      label = "Pi Memory";
      path = "/home/artur/.pi/agent/memory";
      devices = [ "docker" ];
      fsWatcherEnabled = true;
    };
  };

  # ---------------------------------------------------------------
  # 6. Tailscale — mesh-VPN до остальных машин
  # ---------------------------------------------------------------
  # Модуль сам ставит firewall.checkReversePath = "loose" — без этого
  # ломается маршрутизация через tailscale0.
  # После ребилда авторизация делается один раз вручную: sudo tailscale up
  services.tailscale.enable = true;
  # artur — оператор демона: `tailscale up/down/set` без sudo. Нужно
  # плагину davemhammer/tailscale в баре noctalia (подключение, exit node).
  services.tailscale.extraSetFlags = [ "--operator=artur" ];
  networking.firewall.trustedInterfaces = [ "tailscale0" ];

  # ---------------------------------------------------------------
  # LocalSend — порт для обнаружения и приёма файлов
  # ---------------------------------------------------------------
  # Протокол один и тот же на обоих: UDP — multicast-обнаружение устройств,
  # TCP — сама передача. Без этой дырки телефон ноут просто не увидит
  # (отправлять с ноута можно было бы, принимать — нет).
  networking.firewall.allowedTCPPorts = [ 53317 ];
  networking.firewall.allowedUDPPorts = [ 53317 ];

  # Enable the OpenSSH daemon.
  services.openssh.enable = true;
  # Только по ключу: порт 22 открыт, а пароль — это подбор. Ключи — в
  # users.users.artur.openssh.authorizedKeys выше.
  services.openssh.settings = {
    PasswordAuthentication = false;
    KbdInteractiveAuthentication = false;
  };
}
