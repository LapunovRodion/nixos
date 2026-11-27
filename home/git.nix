{
  # --- git + delta: диффы сплитом с подсветкой ---
  # programs.git включён именно ради delta: интеграция пишется в
  # programs.git.iniContent, а он превращается в файл только когда
  # модуль git включён (modules/programs/delta.nix, hasGitConfig).
  # Имя и почта — глобально, отсюда: ~/.config/git/config пишет home-manager
  # (симлинк в /nix/store), так что `git config --global` туда не запишет,
  # менять личность можно только здесь. Репозиторий, которому нужна другая
  # подпись, перебивает это своим `git config --local user.*`.
  # credential.helper — не идентичность, а способ авторизации: gh уже
  # залогинен (gh auth login), пусть git берёт токен оттуда вместо
  # запроса логина/пароля по https.
  programs.git = {
    enable = true;
    settings = {
      user.name = "Rodion";
      user.email = "lapunov.rodion@gmail.com";
      credential.helper = "!gh auth git-credential";
    };
  };
  programs.delta = {
    enable = true;
    enableGitIntegration = true;
    options = {
      navigate = true; # n/N — прыгать по файлам в диффе
      line-numbers = true;
      side-by-side = true;
      hyperlinks = true;
      syntax-theme = "ansi";
    };
  };
}
