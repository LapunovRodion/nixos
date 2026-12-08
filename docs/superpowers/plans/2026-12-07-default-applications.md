# Default applications Implementation Plan

**Goal:** Luciole handles directories and file selection; external web links use Zen's native Little Zen routing.
**Architecture:** Existing NixOS XDG MIME and portal configuration, plus a privileged native Little Zen command-line entry point; no profile replacement.
**Tech Stack:** NixOS, xdg-desktop-portal, Zen Twilight.
**Spec:** `docs/superpowers/specs/2026-12-07-default-applications-design.md`

## Global Constraints
Preserve unrelated MIME associations, desktop portal interfaces, and browser profile settings.

## Review Focus
- Explicit Umbriel FileChooser selection must override the desktop's GTK fallback.
- Common portal selection must also work outside the Umbriel-specific configuration.
- Desktop and laptop share these defaults.
- Existing user MIME entries must remain intact.
- Direct external link launches must not create a regular window, including cold startup. Explicit ordinary launches and New/Private Window actions must keep their native behavior.

## Task 1: Configure and verify defaults
- [x] Inspect existing MIME configuration, installed Luciole portal and native Zen routing implementation.
- [x] Update `modules/desktop.nix` and `modules/umbriel.nix` with explicit defaults.
- Verification, build and activation are left to the user at their explicit request; none were run.

## Task 2: Standalone floating Little Zen
- [x] Trace native cold-start handling and inspect live window identities.
- [x] Add a failing isolated test for direct Little Zen opening, multiple URLs, local HTML, ordinary browser launches and unsafe URI rejection.
- [x] Register a privileged `--little-window` handler via autoconfig; add the flag to the main desktop launcher only.
- [x] Add a floating, non-maximized Little Zen rule in Umbriel.
- [x] Run isolated Node tests: 4 passed; no Nix verification/build/activation.
- [x] Static review found no important issues; cold browser startup and live compositor behavior remain unverified. After activation, completely restart Zen so its process registers the new command-line handler.
