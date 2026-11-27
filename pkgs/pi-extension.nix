{
  buildNpmPackage,
  importNpmLock,
  lib,
  src,
  files,
  dontNpmBuild ? false,
  buildDependencies ? [ ],
  postBuild ? "",
}:

let
  manifest = lib.importJSON (src + "/package.json");
  lock = lib.importJSON (src + "/package-lock.json");
  devDependencies = lib.getAttrs buildDependencies manifest.devDependencies;
  packages = lib.filterAttrs (
    path: pkg:
    !(pkg.dev or false)
    || builtins.elem path (map (dep: "node_modules/${dep}") buildDependencies)
    || (builtins.elem "esbuild" buildDependencies && lib.hasPrefix "node_modules/@esbuild/" path)
  ) lock.packages;
in
buildNpmPackage {
  pname = lib.last (lib.splitString "/" manifest.name);
  inherit (manifest) version;
  inherit src dontNpmBuild postBuild;

  npmDeps = importNpmLock {
    npmRoot = src;
    package = manifest // {
      inherit devDependencies;
    };
    packageLock = lock // {
      packages = packages // {
        "" = lock.packages."" // {
          inherit devDependencies;
        };
      };
    };
  };
  npmConfigHook = importNpmLock.npmConfigHook;
  npmFlags = [
    "--legacy-peer-deps"
    "--ignore-scripts"
  ];
  npmInstallFlags = lib.optional dontNpmBuild "--omit=dev";

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r package.json node_modules ${lib.escapeShellArgs files} "$out/"
    runHook postInstall
  '';
}
