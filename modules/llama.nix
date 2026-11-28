{ pkgs, ... }:

{
  # Общий CUDA-бэкенд для desktop и laptop. GGUF-модели хранятся
  # отдельно в ~/models; модель и параметры выбираются при запуске.
  environment.systemPackages = [
    (pkgs.llama-cpp.override { cudaSupport = true; })
  ];
}
