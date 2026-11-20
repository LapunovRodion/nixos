{ buildNpmPackage }:

buildNpmPackage {
  pname = "plannotator-pi";
  version = "0.28.67";
  src = ./.;
  npmDepsHash = "sha256-w0DRp7GrtA1qyCmjqIBFkLo38oUU/WAfH470MwqzkVg=";

  # Pi предоставляет собственный SDK. В lockfile остаются зависимости расширения.
  npmFlags = [ "--legacy-peer-deps" "--ignore-scripts" ];
  dontNpmBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r node_modules "$out/"
    runHook postInstall
  '';
}
