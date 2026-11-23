{ buildNpmPackage, nodejs }:

buildNpmPackage {
  pname = "remote-pi-extension";
  version = "0.7.0";
  src = ./.;
  inherit nodejs;
  npmDepsFetcherVersion = 2;
  npmDepsHash = "sha256-IzIU8NpvekUj3Q4JVuK5wQdsDpWrwQHWQjU0iId8Hoc=";
  npmFlags = [ "--legacy-peer-deps" "--ignore-scripts" ];
  dontNpmBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r node_modules "$out/"
    runHook postInstall
  '';
}
