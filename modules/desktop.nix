{
  config,
  inputs,
  pkgs,
  ...
}:

let
  # Iosevka-сборка мимо nixpkgs — см. pkgs/lyth-mono.nix. Был основным
  # моноширинным, теперь запасной: терминал и вся моноширина уехали на
  # JetBrains Mono.
  lyth-mono = pkgs.callPackage ../pkgs/lyth-mono.nix { src = inputs.lyth-mono.outPath; };

  # freshGram — форк Telegram Desktop, нет в nixpkgs. См. pkgs/freshgram.nix.
  freshgram = pkgs.callPackage ../pkgs/freshgram.nix { src = inputs.freshgram.outPath; };

  # Запись экрана одной кнопкой: первый вызов — старт, повторный — стоп.
  # Пока идёт запись, висит уведомление с таймером (обновляется каждые 5 с),
  # чтобы не гадать, пишется сейчас или нет. Демон уведомлений — noctalia.
  screenrec = pkgs.writeShellApplication {
    name = "screenrec";
    runtimeInputs = with pkgs; [
      wf-recorder
      libnotify
      procps
      coreutils
    ];
    text = ''
      dir="$HOME/Videos"
      run="''${XDG_RUNTIME_DIR:-/tmp}"
      idfile="$run/screenrec.notify-id"     # id уведомления, чтобы обновлять его же
      tickfile="$run/screenrec.ticker-pid"  # фоновый цикл-таймер
      namefile="$run/screenrec.filename"

      if pgrep -x wf-recorder >/dev/null 2>&1; then
        # --- СТОП ---
        if [ -f "$tickfile" ]; then kill "$(cat "$tickfile")" 2>/dev/null || true; fi
        # SIGINT, а не SIGKILL: wf-recorder должен корректно дописать контейнер
        pkill -INT -x wf-recorder || true
        for _ in $(seq 1 60); do
          pgrep -x wf-recorder >/dev/null 2>&1 || break
          sleep 0.1
        done
        file="$(cat "$namefile" 2>/dev/null || echo "")"
        id="$(cat "$idfile" 2>/dev/null || echo "")"
        if [ -n "$id" ]; then
          notify-send -a screenrec -r "$id" -t 6000 "Запись остановлена" "$file"
        else
          notify-send -a screenrec -t 6000 "Запись остановлена" "$file"
        fi
        rm -f "$idfile" "$tickfile" "$namefile"
      else
        # --- СТАРТ ---
        mkdir -p "$dir"
        file="$dir/rec-$(date +%Y-%m-%d_%H-%M-%S).mp4"
        echo "$file" > "$namefile"
        wf-recorder -f "$file" >/dev/null 2>&1 &
        sleep 1
        if ! pgrep -x wf-recorder >/dev/null 2>&1; then
          notify-send -a screenrec -u critical "Запись не запустилась" "wf-recorder завершился сразу"
          rm -f "$namefile"
          exit 1
        fi
        # -p печатает id уведомления → потом обновляем его же, а не плодим новые
        id="$(notify-send -a screenrec -p -t 0 "Идёт запись экрана" "00:00" 2>/dev/null || echo "")"
        echo "$id" > "$idfile"
        (
          start="$(date +%s)"
          while pgrep -x wf-recorder >/dev/null 2>&1; do
            sleep 5
            el=$(( $(date +%s) - start ))
            ts="$(printf '%02d:%02d' $(( el / 60 )) $(( el % 60 )))"
            if [ -n "$id" ]; then
              notify-send -a screenrec -r "$id" -t 0 "Идёт запись экрана" "$ts" || true
            fi
          done
        ) &
        echo $! > "$tickfile"
      fi
    '';
  };
in
{
  # ---------------------------------------------------------------
  # 1. Композитор и шелл — modules/umbriel.nix (см. imports в начале).
  # ---------------------------------------------------------------
  # Secret-портал и пароли (Zen, Telegram, git-credential и т.п.).
  services.gnome.gnome-keyring.enable = true;

  # Портал для скриншотов/скриншеринга
  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    # Пакет Luciole уже предоставляет luciole.portal и D-Bus-сервис.
    config.common."org.freedesktop.impl.portal.FileChooser" = [ "luciole" ];
  };

  # Обязателен вместе с xdg.portal: document-portal монтирует
  # /run/user/1000/doc через FUSE и без setuid-обёртки fusermount3
  # падает на каждом входе («fuse init failed»), из-за чего система
  # всегда висит в состоянии degraded. Обёртки создаёт только этот
  # модуль — самого пакета fuse3 в systemPackages недостаточно.
  programs.fuse.enable = true;

  services.gvfs.enable = true; # корзина, сеть (smb/sftp), телефоны по MTP, admin:// (root)
  programs.gdk-pixbuf.modulePackages = [ pkgs.webp-pixbuf-loader ];

  # Luciole — папки и выбор файлов; внешние веб-ссылки — Zen Twilight.
  # Основной desktop-launcher передаёт ссылки напрямую в Little Zen (ниже).
  xdg.mime.defaultApplications = {
    "inode/directory" = "dev.noctalia.luciole.desktop";
    "x-scheme-handler/http" = "zen-twilight.desktop";
    "x-scheme-handler/https" = "zen-twilight.desktop";
    "text/html" = "zen-twilight.desktop";
    "application/xhtml+xml" = "zen-twilight.desktop";
  };

  environment.systemPackages = with pkgs; [
    firefoxpwa
    (let
      aquilum = appimageTools.wrapType2 rec {
        pname = "aquilum";
        version = "0.3.39";
        src = fetchurl {
          url = "https://github.com/Freaction/Aquilum/releases/download/v${version}/Aquilum_${version}_amd64.AppImage";
          hash = "sha256-D6HYP3JXvqvj7Htk5VPqGIaD6yLEkuVC1KM178Yq6bA=";
        };
      };
    in
    symlinkJoin {
      name = "aquilum-desktop";
      paths = [
        aquilum
        (makeDesktopItem {
          name = "aquilum";
          desktopName = "Aquilum";
          exec = "${aquilum}/bin/aquilum";
          icon = "accessories-text-editor";
          categories = [ "Office" ];
        })
      ];
    })
    inputs.luciole.packages.${stdenv.hostPlatform.system}.default
    kitty # терминал (единственный; вместо alacritty/rio)
    xwayland-satellite # X11-приложения
    # Зеркалирование монитора. Своего дублирования выходов у композитора нет:
    # wl-mirror показывает содержимое одного выхода в окне, которое можно
    # сразу развернуть на весь экран на другом мониторе.
    #
    # Последний аргумент — ИСТОЧНИК, --fullscreen-output — ПРИЁМНИК:
    #   wl-mirror --fullscreen-output HDMI-A-2 HDMI-A-1   Acer → Samsung
    #   wl-mirror HDMI-A-1                                просто окном
    #
    # Осторожно с -f: это --freeze (заморозить картинку), а НЕ fullscreen.
    # Полный экран без указания монитора — -F.
    #
    # Может ругаться «missing ext_image_copy_capture protocol»: если
    # протокола у композитора нет, wl-mirror сам откатывается на screencopy-dmabuf
    # и работает. Сообщение безобидное.
    wl-mirror

    # ---- Перенос по чеклисту [[04 - План переноса на NixOS]] ----
    # Терминал: kitty — объявлен выше в блоке «графическое окружение» как единственный.
    # Буфер обмена: история — ВСТРОЕННАЯ в noctalia (`panel-toggle clipboard`),
    # поэтому cliphist/wl-clip-persist не нужны. wl-clipboard оставлен ради
    # wl-copy/wl-paste в CLI и пайплайнах.
    wl-clipboard
    # Скриншоты снимает noctalia (`screenshot-region` / `screenshot-fullscreen`).
    # Эти пакеты закрывают то, чего нет ни у неё, ни у Umbriel: аннотации и видео.
    grim # захват в файл из CLI (для скриптов/пайплайнов)
    slurp # выбор области мышью → координаты, в связке с grim
    # satty (редактор снимка) — programs.satty в home/media.nix, вместе с конфигом
    wf-recorder # запись видео экрана
    libnotify # notify-send — индикация записи (демон уведомлений = noctalia)
    screenrec # обёртка старт/стоп записи с таймером, см. let выше
    # ---- Картинки ----
    # gthumb — просмотрщик + быстрые правки (кроп, поворот, ресайз, коррекция)
    # и пакетные операции над папкой; единственный хендлер image/* для
    # xdg-open. satty в эту роль не входит: он аннотирует свежий снимок из
    # пайплайна noctalia/grim, а не готовый файл с диска.
    gthumb
    xarchiver # просмотр и распаковка архивов
    impression # запись ISO/img на флешку
    imagemagick
    ffmpeg
    # CLI-утилиты
    # ---- Зависимости плагинов noctalia (см. [[08 - Кастомизация (rice)]]) ----
    # Плагины ставятся из витрины noctalia (состояние — в ~/.local/state/noctalia),
    # но их внешние зависимости обязаны быть в системе, иначе плагин молча мёртв.
    bitwarden-cli
    # `bw` — плагин noctalia/bitwarden ходит в локальный `bw serve`,
    # а не в облако. Под свой Vaultwarden: `bw config server <url>`
    # ОДИН РАЗ до логина (или Server URL в настройках плагина).
    bitwarden-desktop # GUI-клиент того же Vaultwarden (vault.home.coresim.win на docker)
    python3 # хуки и MCP-шим плагина lowcache/claude-companion (stdlib, без pip)
    playerctl # «что играет»: шим claude-companion + медиа-бинды Umbriel
    fzf
    # file-search и nix-search; home-manager кладёт свой fzf
    # только в профиль пользователя, а не в PATH сервиса noctalia
    glib # gdbus — file-search
    nix-search-tv # индекс для nix-search (/nix в лаунчере)
    qrencode # qrcode
    # fel/ocr: tesseract только с нужными языками — полный набор
    # traineddata весит сотни мегабайт. grim и slurp уже есть.
    (tesseract.override {
      enableLanguages = [
        "eng"
        "rus"
      ];
    })
    jq # davemhammer/tailscale и claude-cockpit разбирают JSON
    # ---- Batch 3a: мессенджеры, торрент (из nixpkgs) ----
    vesktop # Discord-клиент (вместо discord)
    freshgram # форк Telegram (materialgram + фичи AyuGram), бинарник freshGram
    qbittorrent # торренты
    # ---- Связь с телефоном ----
    # Из тройки KDE Connect / scrcpy / LocalSend взят только LocalSend (ревизия
    # 2026-07-27): нужна была разовая передача файлов, а не уведомления и экран.
    # Фоновая синхронизация папок и так на syncthing (см. ниже).
    localsend
    # scrcpy — только как вебка по Wi-Fi (2026-10-28), v4l2loopback см. boot.
    # Один раз: «Отладка по Wi-Fi» → adb pair IP:PORT; дальше adb connect IP:PORT и
    # scrcpy --video-source=camera --camera-facing=back --v4l2-sink=/dev/video9 --no-playback
    scrcpy
    android-tools

    # ---- Batch 3b: браузер (из стороннего flake) ----
    # Zen — Twilight (ночные сборки) ради Little Zen: маленькое окно для
    # внешних ссылок, влито в dev 2026-11-15, в стабильной (1.24.2b) его нет.
    # История: Twilight стояла с 2026-07-28, 2026-09-29 откат на beta — в
    # 1.23t не инициализировался UIState синка («not signed in», пространства
    # между машинами не ходили); 2026-11-18 снова Twilight (1.25t).
    # Назад на beta — только когда beta догонит Firefox Twilight: профиль,
    # открытый более новым Firefox, старая сборка уже не откроет.
    # Профиль общий у обеих веток (Vendor=Mozilla, Name=Zen), так что
    # история, вкладки, user.js и тема из noctalia остаются на месте.
    # Бинарь и .desktop называются zen-twilight.
    #
    # Гибрид с NVIDIA (ноут): Zen видит только EGL от Mesa. Иначе его
    # видеодекодер (RDD) открывал /dev/nvidia0 и будил спящую dGPU, хоть
    # VA-API и прибит к iGPU (hosts/laptop) — замер 2026-10-15: dGPU не спала
    # ~30% времени. Обратная сторона: `nvidia-offload zen-twilight` не сработает.
    #
    # Шпаргалка F1, номера вкладок и подсказки (home/zen/chrome.js) —
    # привилегированный JS через autoconfig (mozilla.cfg). У Zen из flake он
    # сам по себе не работает, проверено headless 2026-11-13:
    #  - лаунчеры zen/zen-bin — симлинки в unwrapped, и Gecko ищет
    #    defaults/pref по realpath бинаря, т.е. мимо mozilla.cfg обёртки →
    #    копируем оба файла (≈1 МБ) внутрь обёртки;
    #  - cfg исполняется в песочнице (нет Services/ChromeUtils) → снимаем её.
    # Скрипт вставляется в cfg текстом: loadSubScript не берёт file://.
    # extraPrefsFiles, а не extraPrefs: тот идёт через heredoc без кавычек,
    # и шелл раскрыл бы доллары и обратные кавычки в JS.
    #
    # Расширения — политикой (ставятся/сносятся сами на обеих машинах):
    # Tridactyl с нативным помощником (tridactylrc из файла, :editor, темы),
    # Vimium C снят — два vim-расширения дерутся за одни клавиши.
    # policies.json кладём в обёртку руками (ниже): после копии лаунчера Zen
    # читает distribution/ обёртки, а там wrapFirefox пишет свой пустой —
    # параметр extraPolicies флейка уходит в unwrapped и не доходит.
    # Помощник обёртка линкует при каждом запуске в ~/.mozilla/native-messaging-hosts.
    (
      let
        tridactyl = pkgs.runCommand "tridactyl-xpi" { } ''
          install -Dm444 ${inputs.tridactyl} "$out/tridactyl.xpi"
        '';
        firefoxpwaExtension = pkgs.fetchurl {
          url = "https://addons.mozilla.org/firefox/downloads/file/5103902/pwas_for_firefox-2.20.1.xpi";
          hash = "sha256-zYYjtgmzO0yTMtZCqYRJY3vg33yjUxANc1/m7/7phUM=";
        };
        policies = pkgs.writeText "zen-policies.json" (
          builtins.toJSON {
            policies.ExtensionSettings = {
              "tridactyl.vim@cmcaine.co.uk" = {
                installation_mode = "force_installed";
                updates_disabled = true;
                install_url = "file://${tridactyl}/tridactyl.xpi";
              };
              "vimium-c@gdh1995.cn".installation_mode = "blocked";
              "firefoxpwa@filips.si" = {
                installation_mode = "normal_installed";
                install_url = "file://${firefoxpwaExtension}";
              };
            };
          }
        );
        zen =
          (inputs.zen-browser.packages.${pkgs.stdenv.hostPlatform.system}.twilight.override {
            nativeMessagingHosts = [
              pkgs.tridactyl-native
              pkgs.firefoxpwa
            ];
            extraPrefsFiles = [
              (pkgs.writeText "zen-chrome.cfg" ''
                ${builtins.readFile ../home/zen/little-window.js}
                Services.obs.addObserver(window => {
                  const { document } = window;
                  ${builtins.readFile ../home/zen/chrome.js}
                }, "browser-delayed-startup-finished");
              '')
            ];
          }).overrideAttrs
            (o: {
              buildCommand = o.buildCommand + ''
                cd $out/lib/zen-bin-*
                for b in zen zen-bin; do cp --remove-destination "$(readlink -f $b)" $b; done
                echo 'pref("general.config.sandbox_enabled", false);' >> defaults/pref/autoconfig.js
                ln -sf ${policies} distribution/policies.json
                # Только основной запуск по ссылке; действия New/Private Window не меняем.
                substituteInPlace $out/share/applications/zen-twilight.desktop \
                  --replace-fail 'Exec=zen-twilight --name zen-twilight %U' \
                    'Exec=zen-twilight --name zen-twilight --little-window %U'
              '';
            });
      in
      if config.hardware.nvidia.prime.offload.enable then
        pkgs.symlinkJoin {
          name = "zen-twilight-mesa-egl";
          paths = [ zen ];
          nativeBuildInputs = [ pkgs.makeWrapper ];
          postBuild = ''
            wrapProgram $out/bin/zen-twilight \
              --set __EGL_VENDOR_LIBRARY_FILENAMES /run/opengl-driver/share/glvnd/egl_vendor.d/50_mesa.json
          '';
        }
      else
        zen
    )
    # ---- Почта ----
    thunderbird
    tutanota-desktop

    # ---- Видео ----
    # mpv — плеер локальных файлов (в первую очередь того, что накачал
    # qbittorrent) и ссылок: yt-dlp вшит в обёртку пакета, поэтому
    # `mpv <ссылка на youtube>` работает без отдельной установки.
    # Взят вместо VLC ради веса и того, что настраивается декларативно:
    # конфиг и бинды (включая кириллические зеркала) — programs.mpv в
    # home/media.nix, здесь только пакет, схема та же, что у kitty.
    # Плеер в системе единственный, поэтому он же хендлер video/* для
    # xdg-open — mimeApps настраивать не требуется.
    mpv

    # ---- Игры: Lutris (второй способ, кроме Steam см. ниже) ----
    # Не-Steam Windows-игры: GOG, Epic, автономные .exe. Отдельного
    # NixOS-модуля programs.lutris в этом срезе nixpkgs ещё нет —
    # заводим обычными пакетами. 32-битная графика уже включена модулем
    # steam ниже, отдельно не нужна. Системный wine и winetricks — база
    # и ручная донастройка префиксов; сам Lutris при установке игры
    # докачивает свои раннеры (wine-ge, DXVK, vkd3d) под конкретную игру.
    # Ноут (гибрид, PRIME offload): чтобы игра шла на dGPU, а не на iGPU,
    # в настройках игры в Lutris → System options → Command prefix
    # прописать nvidia-offload — тот же приём, что и для Steam ниже.
    lutris
    mangohud # оверлей FPS/нагрузки: MANGOHUD=1 %command% в Steam, или в Lutris
    wineWow64Packages.stable # не wineWowPackages — тот deprecated в этом nixpkgs
    winetricks
  ];

  # ---------------------------------------------------------------
  # Steam — модулем, а не пакетом
  # ---------------------------------------------------------------
  # `pkgs.steam` в systemPackages не хватает: модуль ещё включает 32-битную
  # графику (hardware.graphics.enable32Bit — без неё не запустится ничего
  # 32-битного, а это половина библиотеки) и ставит steam-run.
  # ВАЖНО про ноут: там гибрид (дисплей на AMD, NVIDIA по PRIME offload),
  # и игра по умолчанию пойдёт на iGPU. Чтобы она шла на dGPU, в свойствах
  # игры в Steam → Launch Options прописать:  nvidia-offload %command%
  # На десктопе видеокарта одна — ничего дописывать не нужно.
  programs.steam.enable = true;
  # Steam сам выбирает кэш провайдера RETN в Риге (source priority class 11)
  # и качает только с него — вечером это ~35–40 Мбит/с при свободном канале
  # ~100. Смена региона загрузки не помогает: кэш выбирается по IP. Без него
  # Steam уходит на обычные серверы Valve. Если станет хуже — убрать.
  networking.hosts."0.0.0.0" = [
    "cache3-rix-retn.steamcontent.com"
    "cache4-rix-retn.steamcontent.com"
  ];

  # gamemode — на время игры поднимает приоритет процесса и переключает
  # CPU governor на performance. В Steam: Launch Options → gamemoderun %command%
  # (вместе с оверлеем: gamemoderun mangohud %command%). В Lutris — галка
  # «Enable Feral GameMode» в System options.
  programs.gamemode.enable = true;
  # rtkit — выдаёт потокам PipeWire realtime-приоритет. Без него data-loop
  # остаётся обычным SCHED_OTHER и под полной загрузкой CPU не успевает
  # отдать буфер: в играх скрипы и треск. Проверка:
  #   ps -eLo cls,rtprio,comm | grep data-loop   → FF/RR, не TS
  security.rtkit.enable = true;
  # gamescope — микрокомпозитор Valve вокруг одной игры: своё разрешение,
  # FSR-апскейл, ограничение FPS, изоляция от композитора. Когда игра капризничает
  # с полноэкранным режимом под Wayland:
  #   gamescope -W 1920 -H 1080 -f -- %command%
  programs.gamescope.enable = true;

  # ---------------------------------------------------------------
  # Шрифты (Batch 4)
  # Арчевые имена из плана → атрибуты nixpkgs; nerd-fonts переехали
  # в неймспейс nerd-fonts.*, noto-emoji → noto-fonts-color-emoji.
  # ---------------------------------------------------------------
  fonts = {
    enableDefaultPackages = true;
    packages = with pkgs; [
      # Iosevka-сборка с Nerd-глифами внутри. Держим ради охвата:
      # ~17900 кодовых точек — ловит то, чего нет в JetBrains Mono.
      # Четыре веса плюс курсивы.
      # Основным больше не является — узкий, и на крупном кегле это
      # видно; моноширина везде уехала на JetBrains Mono.
      lyth-mono

      # Основной гротеск: интерфейсы GTK и текст в вебе, где сайт
      # не назвал шрифт сам. Берём ibm-plex.sans, а не ibm-plex
      # целиком: полный пакет тянет арабский, деванагари, тайский,
      # иврит, японский и корейский — 334 МиБ замыкания против 5.3.
      # Не путать с ibm-plex.sans-variable: там семейство называется
      # «IBM Plex Sans Var», и defaultFonts по имени его не найдёт.
      ibm-plex.sans

      # Основной шрифт с засечками: длинные статьи, читалки, всё,
      # что просит serif. ParaType рисовал его по госпрограмме под
      # русский, так что кириллица здесь первична, а не пририсована
      # к латинице задним числом.
      paratype-pt-serif

      nerd-fonts.jetbrains-mono # ttf-jetbrains-mono-nerd
      # Шрифт шелла noctalia (как у Caelestia), кириллица есть.
      rubik
      noto-fonts # noto-fonts
      noto-fonts-cjk-sans # noto-fonts-cjk
      # DejaVu, Liberation и Noto Color Emoji отдельно не нужны: их уже
      # ставит enableDefaultPackages выше.
    ];
    fontconfig.defaultFonts = {
      # JetBrains Mono самодостаточен: сборка Nerd Fonts, иконки и
      # powerline у него свои. Lyth — страховка на экзотику,
      # у Lyth охват шире всех (~17900 знаков).
      # Здесь ВЕЗДЕ имена без суффикса Mono: он нужен только терминалу,
      # где иконочные глифы обязаны быть одинарной ширины (см.
      # programs.kitty в home/kitty/default.nix).
      monospace = [
        "JetBrainsMono Nerd Font"
        "LythMonoTerm Nerd Font"
      ];

      # Noto остаётся вторым не как «запасной похуже», а как ловец
      # экзотики: у Plex 893 знака, у PT Serif 717 — обоим хватает
      # на кириллицу с типографикой, но на греческом, деванагари
      # или стрелках подхватит уже Noto.
      sansSerif = [
        "IBM Plex Sans"
        "Noto Sans"
      ];
      serif = [
        "PT Serif"
        "Noto Serif"
      ];
      emoji = [ "Noto Color Emoji" ];
    };
  };
}
