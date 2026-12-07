{
  fetchzip,
  lib,
  libX11,
  libxkbcommon,
  pkg-config,
  python3,
  rustPlatform,
  wayland,
  writeShellApplication,
}:
let
  renderer = rustPlatform.buildRustPackage {
    pname = "asciieye-kitty-renderer";
    version = "0-unstable-2026-12-07";

    src = fetchzip {
      url = "https://codeload.github.com/excepterr/asciieye/tar.gz/9acf648068805c035641bdf5d722099b9e8b3677";
      extension = "tar.gz";
      hash = "sha256-6dRnTS8P3Odl0khnDFtOYL4WEpX953fLv3vGnQsU4i0=";
    };
    cargoHash = "sha256-g1fIZR/uzapbuXphHI7LCtWX7Y4iZPNgUR3hp0usQFY=";
    nativeBuildInputs = [ pkg-config ];
    buildInputs = [ libX11 libxkbcommon wayland ];
    postPatch = ''
      cp ${./terminal.rs} src/main.rs
    '';
    meta.license = lib.licenses.mit;
  };
in
writeShellApplication {
  name = "kitty-asciieye";
  text = ''
    exec ${lib.getExe python3} ${./splash.py} ${renderer}/bin/asciieye "$@"
  '';
}
