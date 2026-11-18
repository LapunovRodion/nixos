{ lib, stdenv, fetchurl, autoPatchelfHook }:

# plannotator — браузерное ревью планов/диффов для агентов. В nixpkgs нет.
# Бинарь из релизов — это Bun-сборка: JS лежит в ELF-секции .bun, поэтому
# patchelf её не ломает, но strip бы срезал. Из библиотек нужен только glibc.
# Плагин Claude Code (хуки, зовущие этот бинарь) ставится в самом claude:
#   /plugin marketplace add backnotprop/plannotator
#   /plugin install plannotator@plannotator
stdenv.mkDerivation rec {
  pname = "plannotator";
  version = "0.28.67";

  src = fetchurl {
    url = "https://github.com/backnotprop/plannotator/releases/download/v${version}/plannotator-linux-x64";
    hash = "sha256-OTNZBc2VOUQteugwlKRkx5ae5VYou4kQUBbkl/fmh+s=";
  };

  dontUnpack = true;
  dontStrip = true;
  nativeBuildInputs = [ autoPatchelfHook ];

  installPhase = ''
    install -Dm755 $src $out/bin/plannotator
  '';

  meta = {
    description = "Annotate and review coding agent plans and diffs in the browser";
    homepage = "https://github.com/backnotprop/plannotator";
    license = lib.licenses.asl20;
    mainProgram = "plannotator";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
