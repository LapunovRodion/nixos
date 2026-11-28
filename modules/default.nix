{ inputs, ... }:

{
  imports = [
    ./agents.nix
    ./base.nix
    ./desktop.nix
    ./llama.nix
    ./networking.nix
    ./options.nix
    ./umbriel.nix
    inputs.agenix.nixosModules.default
    inputs.claude-desktop.nixosModules.default
    inputs.nix-index-database.nixosModules.nix-index
    inputs.home-manager.nixosModules.home-manager
  ];

  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;
  home-manager.extraSpecialArgs = { inherit inputs; };
  # Когда HM забирает под себя файл, который до этого лежал в ~/.config
  # обычным файлом, активация падает: «existing file is in the way».
  # С этим ключом HM сам отодвигает его в <имя>.hm-bak и идёт дальше.
  # Понадобилось при переносе конфига niri в git.
  home-manager.backupFileExtension = "hm-bak";
  home-manager.users.artur = import ../home;
}
