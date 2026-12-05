{ pkgs, inputs, ... }:

let
  llamaPkgs = import inputs.llama-nixpkgs {
    inherit (pkgs.stdenv.hostPlatform) system;
    inherit (pkgs) config;
  };
in
{
  # Общий CUDA-бэкенд для desktop и laptop. GGUF-модели хранятся
  # отдельно в ~/models; модель и параметры выбираются при запуске.
  # Собственный nixpkgs удерживает и llama, и CUDA-зависимости при nfu.
  environment.systemPackages = [
    (llamaPkgs.llama-cpp.override { cudaSupport = true; })
  ];
}
