{
  buildNpmPackage,
  importNpmLock,
  lib,
  src,
}:

let
  manifest = lib.importJSON (src + "/package.json");
  lock = lib.importJSON (src + "/package-lock.json");

  # These packages build in place using npm tools from the repository root.
  localPackages = {
    acp-kernel = "kernel";
    billion-context-pi-subagents = "pi-subagents";
  };
  remoteDevDependencies = builtins.removeAttrs manifest.devDependencies (
    (builtins.attrNames localPackages) ++ [ "@earendil-works/pi-coding-agent" ]
  );
  remotePackages = lib.filterAttrs (
    path: _:
    !(lib.hasPrefix "node_modules/@earendil-works/pi-coding-agent" path)
    && !(builtins.elem path (builtins.attrValues localPackages))
    && !(builtins.elem path (map (name: "node_modules/${name}") (builtins.attrNames localPackages)))
  ) lock.packages;
in
buildNpmPackage {
  pname = manifest.name;
  inherit (manifest) version;
  inherit src;

  npmDeps = importNpmLock {
    npmRoot = src;
    package = manifest // {
      devDependencies = remoteDevDependencies;
    };
    packageLock = lock // {
      packages = remotePackages // {
        "" = lock.packages."" // {
          devDependencies = remoteDevDependencies;
        };
      };
    };
  };
  npmConfigHook = importNpmLock.npmConfigHook;
  npmFlags = [
    "--legacy-peer-deps"
    "--ignore-scripts"
  ];

  postPatch = ''
    # The bundled Pi extension gets its SDK from the host at runtime.
    substituteInPlace pi-subagents/package.json \
      --replace-fail "tsup && tsc --emitDeclarationOnly" "tsup"
  '';

  preBuild = lib.concatMapAttrsStringSep "\n" (name: path: ''
    ln -s "../${path}" "node_modules/${name}"
  '') localPackages;

  postBuild = ''
    npm prune --omit=dev --legacy-peer-deps --ignore-scripts
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r LICENSE package.json dist node_modules "$out/"
    runHook postInstall
  '';
}
