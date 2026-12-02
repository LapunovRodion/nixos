{
  stdenvNoCC,
  nodejs,
  pnpm,
  fetchPnpmDeps,
  pnpmConfigHook,
  npmHooks,
  src,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "chartli";
  inherit src;
  inherit (builtins.fromJSON (builtins.readFile (src + "/package.json"))) version;

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    inherit pnpm;
    fetcherVersion = 5;
    hash = "sha256-0dpOTrntxI8JtyzfGmQC5gcni0L8dxdkLxE48k0uydQ=";
  };

  nativeBuildInputs = [ nodejs pnpm pnpmConfigHook npmHooks.npmInstallHook ];
  dontNpmPrune = true;

  buildPhase = ''
    runHook preBuild
    pnpm run build
    runHook postBuild
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    export CI=1 TERM=dumb NO_COLOR=1
    timeout 10 "$out/bin/chartli" --help | grep 'Render terminal charts'
    printf '1\n3\n2\n' > "$TMPDIR/chartli-data.txt"
    fromFile=$(timeout 10 "$out/bin/chartli" "$TMPDIR/chartli-data.txt" -t spark </dev/null)
    fromStdin=$(timeout 10 "$out/bin/chartli" -t spark < "$TMPDIR/chartli-data.txt")
    printf '%s\n' "$fromFile" | grep '[▁▂▃▄▅▆▇█]'
    test "$fromFile" = "$fromStdin"
    runHook postInstallCheck
  '';

  meta = {
    description = "Render charts from numeric data in the terminal";
    homepage = "https://github.com/ahmadawais/chartli";
    mainProgram = "chartli";
  };
})
