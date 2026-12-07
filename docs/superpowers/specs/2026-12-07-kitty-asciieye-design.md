# ASCII Eye at kitty startup

## Intent

Show the upstream animated ASCII Eye when opening an ordinary kitty terminal. The first key dismisses the splash without reaching fish. Fish and Starship then start in the same window and working directory. Launches with explicit commands, such as `kitty -e yazi`, remain unchanged.

## Approach

Approved: reuse the upstream Rust renderer and present its frames with the Kitty Graphics Protocol. The alternative, patching the original graphical app to exit on a key and opening kitty afterwards, was rejected in favor of a single window without a focus handoff. Do not start the splash from fish's init, which would also affect nested shells.

Register a default shell launcher for graphical kitty, with the existing fish as its final `exec`. Show the splash once on the first pane of a fresh kitty process; new tabs, splits, and OS windows added to an already-running process skip it. Pin upstream source and dependencies in Nix. The splash runs only with a kitty TTY, uses a 15 FPS ceiling, tracks the pointer over the terminal, and has declarative theme and size. Do not port the desktop settings UI. Use terminal-scoped image IDs and restore terminal modes and graphics on exit. On launch or render failure, skip the splash and still start fish. Preserve direct CLI commands and child process working directories.

## Verification

Build the pinned Nix package, exercise the launcher and terminal protocol on a PTY, and smoke-test actual kitty. Check first-key consumption, mouse motion not dismissing the splash, cleanup, explicit-command bypass, and fish fallback on failure. Measure CPU and PSS on the graphical smoke test rather than assuming a reduction.
