{
  config,
  inputs,
  pkgs,
  ...
}:

let
  plannotator = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.plannotator;

  # Hermes Desktop — официальный GUI к Hermes Agent из его flake. Подключается
  # к агенту на сервере docker: Settings → Gateways → Remote gateway,
  # https://hermes.home.coresim.win (только из tailnet), логин/пароль —
  # HERMES_DASHBOARD_BASIC_AUTH_* в /var/lib/secrets/hermes.env на docker.
  # minimal: локальный агент только с ядром (без интеграций, whisper и т. п., −~1 ГБ) —
  # в remote-режиме всё выполняется на сервере, локальный агент не используется.
  hermes-desktop =
    inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.minimal.hermesDesktop;

  proxyAddr = config.local.proxyAddress;
  inherit (config.local) proxyBypass;

  # claude-code, всегда ходящий через hysteria (http-прокси на 3128).
  # Обёртка, а не глобальные HTTPS_PROXY — через VPN идёт только claude,
  # остальная система работает напрямую.
  # Именно http-прокси, а не socks5: он резолвит имена на стороне сервера,
  # поэтому не упирается в отсутствие IPv6 у VPN-сервера.
  #
  # Ghidra для MCP-сервера REA: он наследует окружение claude. analyzeHeadless
  # из lib/ghidra берёт java из PATH (обёртка bin/ghidra его не даёт), поэтому
  # openjdk21 — тот же JDK, с которым собран пакет.
  claude-code-vpn = pkgs.symlinkJoin {
    name = "claude-code-vpn";
    paths = [ pkgs.claude-code ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/claude \
        --set HTTPS_PROXY "http://${proxyAddr}" \
        --set HTTP_PROXY  "http://${proxyAddr}" \
        --set NO_PROXY    "${proxyBypass}" \
        --set GHIDRA_INSTALL_DIR "${pkgs.ghidra}/lib/ghidra" \
        --prefix PATH : "${pkgs.openjdk21}/bin"
    '';
  };

  # Pi и запускаемые им команды наследуют настройки прокси Hysteria.
  pi-coding-agent-vpn = pkgs.symlinkJoin {
    name = "pi-coding-agent-vpn-${pkgs.pi-coding-agent.version}";
    inherit (pkgs.pi-coding-agent) meta;
    paths = [ pkgs.pi-coding-agent ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/pi" \
        --set http_proxy "http://${proxyAddr}" \
        --set https_proxy "http://${proxyAddr}" \
        --set all_proxy "http://${proxyAddr}" \
        --set no_proxy "${proxyBypass},remote-pi.home.coresim.win" \
        --set HTTP_PROXY "http://${proxyAddr}" \
        --set HTTPS_PROXY "http://${proxyAddr}" \
        --set ALL_PROXY "http://${proxyAddr}" \
        --set NO_PROXY "${proxyBypass},remote-pi.home.coresim.win" \
        --set NODE_USE_ENV_PROXY 1
    '';
  };

  tuios-cli = pkgs.symlinkJoin {
    name = "tuios-cli";
    paths = [ pkgs.tuios ];
    postBuild = ''
      rm "$out/bin/tuios-web"
    '';
  };

  # Claude Desktop, целиком ходящий через hysteria (http-прокси на 3128).
  # Это Electron: сам бинарь запускается лаунчером по .desktop (Exec=claude-desktop,
  # резолвится через PATH), поэтому заворачиваем бинарь — обёртка подхватится сама.
  # Chromium без GNOME/KDE (Umbriel) берёт прокси из СТРОЧНЫХ http_proxy/https_proxy;
  # дочерние node/MCP-процессы («ноды») — из привычных HTTP_PROXY/HTTPS_PROXY.
  # Задаём оба регистра → через VPN идёт и приложение, и его ноды («полностью»).
  # `default` — единственный пакет флейка (официальный .deb, уже самодостаточный
  # Electron-трей без FHS-костылей), в отличие от старого k3d3-флейка с
  # claude-desktop-with-fhs.
  claude-desktop-base = inputs.claude-desktop.packages.${pkgs.stdenv.hostPlatform.system}.default;
  claude-desktop-vpn = pkgs.symlinkJoin {
    name = "claude-desktop-vpn";
    paths = [ claude-desktop-base ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/claude-desktop \
        --set https_proxy "http://${proxyAddr}" \
        --set http_proxy  "http://${proxyAddr}" \
        --set all_proxy   "http://${proxyAddr}" \
        --set no_proxy    "${proxyBypass}" \
        --set HTTPS_PROXY "http://${proxyAddr}" \
        --set HTTP_PROXY  "http://${proxyAddr}" \
        --set ALL_PROXY   "http://${proxyAddr}" \
        --set NO_PROXY    "${proxyBypass}"
    '';
  };
in
{
  imports = [ ./codex.nix ];

  environment.systemPackages = with pkgs; [
    claude-code-vpn
    ghidra
    hermes-desktop
    pi-coding-agent-vpn
    spec-kit
    openspec
    plannotator
    tuios-cli
  ];

  # ---------------------------------------------------------------
  # Claude Desktop — модулем стороннего флейка (nixosModules.default),
  # см. flake.nix и claude-desktop-vpn в let выше.
  # ---------------------------------------------------------------
  programs.claude-desktop = {
    enable = true;
    package = claude-desktop-vpn;
    # Cowork — агент работает в QEMU micro-VM. Модуль сам заводит symlink'и
    # OVMF/virtiofsd в /usr (приложение проверяет только эти абсолютные
    # пути, без env-переопределений) и boot.kernelModules = [ "vhost_vsock" ].
    # Доступ к /dev/kvm — через группу kvm ниже.
    cowork.enable = true;
    cowork.kvmUsers = [ "artur" ];
  };
}
