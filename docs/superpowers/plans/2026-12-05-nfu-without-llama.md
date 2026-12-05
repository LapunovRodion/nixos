# Independent llama updates

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** `nfu` updates all declared inputs except llama; `nflu` updates only llama.

**Architecture / approved design:** Add independent `llama-nixpkgs` input, initially locked to the existing nixpkgs revision. Import it only for CUDA-enabled llama-cpp, including its dependencies. Generate the normal update input list from flake inputs, excluding self and llama-nixpkgs. Keep the configured flake path shell-escaped.

**Tech Stack:** Nix flakes, NixOS, Home Manager, fish abbreviations.

**Spec:** Approved design above (user: «да сделай так»).

## Global Constraints
- Preserve existing user changes, including flake.lock updates.
- Do not build CUDA, update unrelated pins, or switch the running system.
- Commands work outside the flake directory.

## Review Focus
- Initial llama pin equals current nixpkgs lock, avoiding a gratuitous version change.
- Normal update explicitly excludes llama-nixpkgs.
- Newly declared inputs enter the normal list on configuration evaluation.
- Separate command names only llama-nixpkgs.
- Both commands quote the configured flake path.

### Task 1: Isolate package and update commands
**Files:** `flake.nix`, `flake.lock`, `modules/llama.nix`, `home/shell.nix`.
- [x] Run a failing check for the new independent input and abbreviations.
- [x] Add independent nixpkgs input and duplicate the current lock node under its own name without changing existing nodes.
- [x] Import the independent package set for llama with the existing package configuration and host system.
- [x] Replace nfu with an explicit generated input list; add nflu for the isolated input.
- [x] Verify lock integrity, evaluate both host package derivations and abbreviations, and syntax-check generated fish commands without contacting update servers.
- [x] Review the diff; report application via ns. Do not commit unrelated work.
