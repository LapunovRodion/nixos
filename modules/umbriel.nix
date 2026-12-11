{ config, lib, pkgs, ... }:

# =============================================================
# Рабочий стол «Umbriel + noctalia» — системная часть.
# Пользовательские конфиги и X-сервер Steam описаны в home/umbriel.nix.
#
# Включается строкой imports в modules/default.nix.
# =============================================================

let
  # shortcut: бэкпорты из nixpkgs #599397 и #599442, удалить, когда версии дойдут до основного пина.
  backport = pkg: version: hash: extra:
    if lib.versionOlder pkg.version version then
      pkg.overrideAttrs (old: {
        inherit version;
        src = pkgs.fetchFromGitHub {
          owner = "noctalia-dev";
          repo = old.pname;
          tag = "v${version}";
          inherit hash;
        };
      } // extra old)
    else
      pkg;
in
{
  # ---------------------------------------------------------------
  # Композитор: Umbriel
  # ---------------------------------------------------------------
  # Umbriel — от авторов noctalia, конфиг в home/umbriel/config.toml.
  # niri (был запасной сессией) убран 2026-10-08, конфиг — в git-истории.
  programs.umbriel = {
    enable = true;
    package = backport pkgs.umbriel "1.0.0" "sha256-0/aLp/l3SK/QhtxaOtSSCa1pwCbmDiZQZPasCSR9QsI=" (old: {
      nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.bashInteractive ];
      doInstallCheck = true;
    });
    portalPackage = backport pkgs.xdg-desktop-portal-umbriel "1.0.0" "sha256-j74BuybejIxsnURWtjN0Ja6hZTaa3dRNfVlPfgvVl0g=" (_: { });
  };
  # Встроенный umbriel-portals.conf знает только umbriel и gtk.
  # Выбор файлов — Yazi через termfilechooser, Secret — gnome-keyring.
  xdg.portal.config.umbriel = {
    default = [
      "umbriel"
      "gtk"
    ];
    "org.freedesktop.impl.portal.FileChooser" = [ "termfilechooser" ];
    "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
  };

  # greetd + Noctalia Greeter; оформление синхронизируется из шелла.
  services.displayManager.noctalia-greeter = {
    enable = true;
    settings.session.default = "umbriel";
    # Без пароля — только ограниченная синхронизация оформления, не команд.
    passwordlessSyncUsers = [ "artur" ];
  };

  # ---------------------------------------------------------------
  # noctalia v5 (шелл)
  # ---------------------------------------------------------------
  programs.noctalia = {
    enable = true;
    package = backport pkgs.noctalia "5.7.0" "sha256-cYii5OGvs1KscSM72T1zr0BuTxSM6OyaRiGtIzCTwxs=" (_: {
      # Как в nixpkgs: этот тест сломан в 5.7.0.
      disabledTests = [ "noctalia:plugin_file_cache" ];
    });
    recommendedServices.enable = true; # NetworkManager, Bluetooth, UPower, power-profiles-daemon
  };

  # Steam (и игры из него) — на X-сервере xwayland-satellite :7, а не на
  # встроенном Xwayland Umbriel: там главное окно Steam не появляется.
  # Сервис — systemd.user.services.xwayland-satellite-steam в home/umbriel.nix.
  # Игра капризничает под satellite → Launch Options: DISPLAY=:0 %command%
  # Побочно: steam-run тоже получает DISPLAY=:7.
  programs.steam.package = pkgs.steam.override { extraEnv.DISPLAY = ":7"; };

}
