{
  lib,
  appimageTools,
  src,
}:

# freshGram — форк Telegram Desktop (materialgram-вид + фичи AyuGram).
# В nixpkgs его нет. Бинарник собран как официальный tdesktop: почти всё
# (X11, Wayland, GL, звук) грузит через dlopen, поэтому берём AppImage —
# FHS-окружение appimageTools подкладывает эти библиотеки само.
let
  pname = "freshgram";
  version = "release";

  contents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraInstallCommands = ''
    mv $out/bin/${pname} $out/bin/freshGram
    install -Dm444 ${contents}/*.desktop -t $out/share/applications
    cp -r ${contents}/usr/share/icons $out/share/
    # DBusActivatable требует dbus-сервис с путём /usr/bin — запускаем через Exec.
    sed -i '/^DBusActivatable=/d' $out/share/applications/*.desktop
  '';

  meta = {
    description = "Telegram Desktop fork: materialgram look + AyuGram features";
    homepage = "https://github.com/Snowy-Fluffy/freshGram";
    license = lib.licenses.gpl3Only;
    platforms = [ "x86_64-linux" ];
    mainProgram = "freshGram";
  };
}
