{ buildNpmPackage, makeWrapper, nodejs, stdenv, lib }:

buildNpmPackage {
  pname = "pi-extras";
  version = "1.0.0";
  src = ./.;
  inherit nodejs;
  npmDepsHash = "sha256-9R9+HtlzBZpCnhnWPVptT5YGtC44zNAs+oo8L1Hn7Zs=";
  npmFlags = [ "--legacy-peer-deps" "--ignore-scripts" ];
  dontNpmBuild = true;
  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin"
    cp -r node_modules "$out/"
    for tool in qmd playwright-mcp chrome-devtools-mcp; do
      makeWrapper "$out/node_modules/.bin/$tool" "$out/bin/$tool" \
        --prefix PATH : ${lib.makeBinPath [ nodejs ]} \
        --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ stdenv.cc.cc.lib ]}
    done
    runHook postInstall
  '';
}
