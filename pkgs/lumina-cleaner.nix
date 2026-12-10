{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:

buildGoModule {
  pname = "lumina-cleaner";
  version = "1.1.1";

  src = fetchFromGitHub {
    owner = "PzN2s";
    repo = "Lumina";
    rev = "2a8f52590e4e69dd55602cb6b639b006b4a48566";
    hash = "sha256-whnMkTjCNwo+7JaveXCAgxTkGEOVnYBxxomG+IXIoSk=";
  };
  vendorHash = "sha256-EYpl3Mi6aelJZazVKfSxxr8GhGWDEpUuYFmTNZ/dTH8=";

  # Чистим от имени пользователя, не трогаем поколения NixOS.
  postPatch = ''
    substituteInPlace Lumina.go \
      --replace-fail 'if !hasRootPrivileges() {' 'if hasRootPrivileges() {' \
      --replace-fail 'This program requires root privileges. Please run with sudo or pkexec.' 'Run Lumina as your regular user, without sudo.' \
      --replace-fail $'case "nixos":\n\t\ttargets = append(targets,\n\t\t\t&target{label: "Nix GC", path: "/nix/store", selected: false, safe: true},\n\t\t)' "" \
      --replace-fail 'cmds = [][]string{{"timeout", "30", "nix-collect-garbage", "-d"}}' "" \
      --replace-fail 'return m, m.update()' 'return m, func() tea.Msg { return updateMsg{output: "Update via your NixOS configuration."} }' \
      --replace-fail $'m := &model{spinner: spinner.New(spinner.WithSpinner(spinner.Dot)), prevProcCPU: make(map[int]uint64)}\n\t\tmsg := m.update()()' \
        'var msg tea.Msg = updateMsg{output: "Update via your NixOS configuration."}'
  '';

  meta = {
    description = "Terminal cache cleaner and system monitor";
    homepage = "https://github.com/PzN2s/Lumina";
    license = lib.licenses.mit;
    mainProgram = "lumina";
    platforms = lib.platforms.linux;
  };
}
