{
  lib,
  fetchFromGitHub,
  cmake,
  ninja,
  cudaPackages,
  addDriverRunpath,
}:

cudaPackages.backendStdenv.mkDerivation (finalAttrs: {
  pname = "seppia";
  version = "0.6.3";

  src = fetchFromGitHub {
    owner = "sfumato-ai";
    repo = "seppia";
    tag = "v${finalAttrs.version}";
    hash = "sha256-0YeQCHL1O3ZmC8c3Hhf37H2goctgk95DC7bDgYYkzJI=";
  };

  strictDeps = true;
  nativeBuildInputs = [
    cmake
    ninja
    cudaPackages.cuda_nvcc
    addDriverRunpath
  ];
  buildInputs = with cudaPackages; [
    cccl
    cuda_cudart
    libcublas
  ];

  cmakeFlags = [
    (lib.cmakeFeature "CMAKE_CUDA_ARCHITECTURES" "86") # RTX 3060
    (lib.cmakeBool "SEPPIA_BUILD_TESTS" false)
  ];

  # Seppia looks up libcuda.so.1 at runtime with dlopen.
  postFixup = ''
    addDriverRunpath "$out/bin/seppia"
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/seppia" --help >/dev/null
    runHook postInstallCheck
  '';

  meta = {
    description = "CUDA inference engine for Qwen4 and Inkling-2-Mini";
    homepage = "https://github.com/sfumato-ai/seppia";
    license = lib.licenses.bsl11;
    mainProgram = "seppia";
    platforms = [ "x86_64-linux" ];
  };
})
