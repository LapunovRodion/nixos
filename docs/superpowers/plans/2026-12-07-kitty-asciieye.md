# Kitty ASCII Eye Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Play the upstream ASCII Eye in the same kitty pane until the first key, then start normal fish.

**Architecture:** Add a terminal frontend against the pinned upstream renderer and package it with Nix. The kitty default shell launcher runs the frontend and then execs fish; explicit commands bypass it.

**Tech Stack:** Rust, Kitty Graphics Protocol, POSIX TTY, Home Manager, Nix.

**Spec:** `docs/superpowers/specs/2026-12-07-kitty-asciieye-design.md`.

## Global Constraints

- 15 FPS ceiling; no settings UI.
- First key is consumed, mouse motion is not a dismissal.
- Same window and working directory, no background process, fallback to fish on failure.

## Review Focus

- Non-tty startup and unavailable graphics: skip or fail open (Tasks 1–2).
- Mouse events versus keys and cleanup of terminal state: PTY tests (Task 1).
- Existing shell args, `kitty -e`, and working directory: launcher and graphical smoke tests (Task 2).

### Task 1: Terminal renderer and package

**Files:** `home/kitty/asciieye/package.nix`, `home/kitty/asciieye/terminal.rs`, `home/kitty/asciieye/test_terminal.py`.

- [ ] Write `test_first_key_cleans_up`: open a PTY, assert alternate screen and first image placement, simulate mouse motion and assert the child is alive, write `x`, assert exit 0, image deletion, mouse tracking disabled, alternate screen exited and saved termios restored. Add a non-TTY test that does not wait for input.
- [ ] Run the test against the packaged terminal frontend and confirm failure before the frontend exists.
- [ ] Implement the terminal binary against revision `9acf648068805c035641bdf5d722099b9e8b3677`. Reuse upstream frame generation and glyph rendering. Use one image/placement identity, cap resolution and render at most 15 FPS. Use a scoped terminal guard; parse mouse separately from keyboard; reject unsupported or unusable TTYs without blocking. Expose declarative theme/size inputs for the next task.
- [ ] Build with `rustPlatform.buildRustPackage`, pin source and Cargo dependencies; run the PTY suite against that derivation and verify it passes.

### Task 2: Kitty and Home Manager integration

**Files:** `home/kitty/default.nix`, `home/kitty/asciieye/launcher.sh`, `home/kitty/asciieye/test_launcher.py`.

- [ ] Write launcher tests with fake splash and fish: ordinary tty invokes splash then fish exactly once; a failed splash still starts fish; missing tty or non-kitty invocation skips splash; shell invocation with arguments preserves them and bypasses splash; all launches preserve caller CWD.
- [ ] Run launcher tests and verify failure before wiring it up.
- [ ] Package the launcher and set it as the default kitty shell command only. Do not edit fish init or the compositor bindings. Ensure that fish startup/login behavior matches existing kitty behavior.
- [ ] Rerun launcher tests, evaluate the target Home Manager configuration and build the package. Run a fresh kitty with the generated setting: dismiss with a key, verify normal fish/Starship, then verify `kitty -e` bypass separately. Record observed CPU/PSS and leave unrelated changes untouched.
