{ config, pkgs, ... }:

let
  proxy = "http://${config.local.proxyAddress}";
  proxyFlags = ''
    --set https_proxy "${proxy}" \
    --set http_proxy "${proxy}" \
    --set all_proxy "${proxy}" \
    --set no_proxy "${config.local.proxyBypass}" \
    --set HTTPS_PROXY "${proxy}" \
    --set HTTP_PROXY "${proxy}" \
    --set ALL_PROXY "${proxy}" \
    --set NO_PROXY "${config.local.proxyBypass}"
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

  codex-app = pkgs.symlinkJoin {
    name = "codex-app-vpn";
    paths = [ pkgs.chatgpt ];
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
  environment.systemPackages = [
    codex-cli
    codex-app
  ];
}
