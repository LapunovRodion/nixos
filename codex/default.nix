{ pkgs, ... }:

let
  proxy = "http://127.0.0.1:3128";
  proxyFlags = ''
    --set https_proxy "${proxy}" \
    --set http_proxy "${proxy}" \
    --set all_proxy "${proxy}" \
    --set no_proxy "localhost,127.0.0.1,::1" \
    --set HTTPS_PROXY "${proxy}" \
    --set HTTP_PROXY "${proxy}" \
    --set ALL_PROXY "${proxy}" \
    --set NO_PROXY "localhost,127.0.0.1,::1"
  '';

  codex-cli = pkgs.symlinkJoin {
    name = "codex-vpn";
    paths = [ pkgs.codex ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/codex" \
        ${proxyFlags}
    '';
  };

  # Nix-упаковка официального Linux .deb от OpenAI.
  desktopSource = builtins.fetchGit {
    url = "https://git.thomasave.be/thomasave/nix-codex.git";
    rev = "9f92df7f8f2c2b18f2b1e066a18ae023b676fb6c";
  };
  desktopBase = pkgs.callPackage (desktopSource + "/package.nix") { };

  codex-app = pkgs.symlinkJoin {
    name = "codex-app-vpn";
    paths = [ desktopBase ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/chatgpt" \
        --add-flags "--proxy-server=${proxy}" \
        ${proxyFlags}
      ln -s chatgpt "$out/bin/codex-app"

      for desktop in "$out"/share/applications/*.desktop; do
        sed -E \
          -e "s|^Exec=([^[:space:]]+)|Exec=$out/bin/chatgpt|" \
          -e "s|^TryExec=.*|TryExec=$out/bin/chatgpt|" \
          -e 's|^DBusActivatable=true$|DBusActivatable=false|' \
          "$desktop" > "$desktop.tmp"
        mv "$desktop.tmp" "$desktop"
      done
    '';
  };
in
{
  environment.systemPackages = [ codex-cli codex-app ];
}
