# Default applications

## Intent and scope
Use Luciole for directories and portal file selection, and a single floating Little Zen for external web links, including cold browser startup. The user selected both directories and file selection in Plannotator Inbox, then clarified that the terminal must remain tiled and no regular Zen window should appear.

## Approaches
Use existing XDG MIME associations and the installed Luciole portal. Native Zen routing opens a regular browser window before Little Zen on cold startup, so routing preferences alone are insufficient. Do not hide, minimize or close the regular window after opening it: the user wants it not created. Instead, use the existing privileged autoconfig to register an explicit `--little-window` handler which directly calls Zen's native Little Window API. GTK remains the fallback for other portal interfaces; Umbriel retains screencasting and screenshots.

## Design
- `modules/desktop.nix`: keep Luciole as the directory handler; explicitly assign HTTP, HTTPS and HTML to `zen-twilight.desktop`; select Luciole for the common FileChooser portal. Inject the command-line handler through existing autoconfig and add `--little-window` only to the main desktop launcher. No URL means ordinary full browser startup; explicit New/Private Window actions remain untouched.
- `home/zen/little-window.js`: consume external URLs before native browser handlers, permit HTTP(S) and local files only, and prevent regular-window fallback for link invocations.
- `home/umbriel/config.toml`: match Zen windows with titles ending in Little Zen and open them floating, not maximized.
- `modules/umbriel.nix`: explicitly select Luciole for FileChooser in the active desktop portal configuration.
- Preserve user MIME associations and browser routing rules; do not overwrite `~/.config/mimeapps.list` or Zen profile files.

## Verification
The user explicitly requested to perform configuration verification themselves. Do not evaluate, build, or activate the configuration in this session. Isolated Node tests cover the command-line handler without starting Zen or evaluating Nix. Actual Firefox startup and compositor behavior remain runtime checks for the user.
