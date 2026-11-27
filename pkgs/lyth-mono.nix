{
  lib,
  stdenvNoCC,
  src,
  unzip,
  variant ? "LythMonoTermNerdFont",
}:

stdenvNoCC.mkDerivation {
  name = "lyth-mono";

  inherit src;

  nativeBuildInputs = [ unzip ];

  unpackPhase = ''
    runHook preUnpack
    unzip -q "$src"
    runHook postUnpack
  '';

  # В архиве два каталога: TTF и TTF-Unhinted. Берём хинтованный —
  # экран ноутбука не HiDPI настолько, чтобы хинтинг стал лишним.
  installPhase = ''
    runHook preInstall
    install -Dm444 ${variant}/TTF/*.ttf -t $out/share/fonts/truetype
    runHook postInstall
  '';

  meta = {
    description = "Monospace programming font built on Iosevka (${variant})";
    homepage = "https://github.com/why-trv/LythMono";
    license = lib.licenses.ofl;
    platforms = lib.platforms.all;
  };
}
