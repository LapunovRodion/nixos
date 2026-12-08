# Pi Transcript Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the user's prompt easy to find, keep model replies readable, and collapse each tool call to one text row without losing access to its full result.

**Architecture:** Use Pi's theme and native Markdown for conversation text. Add one tool renderer ahead of the other renderers for the collapsed view, delegating to the existing renderer for the expanded view. Keep the compact summary logic testable without running an interactive session.

**Tech Stack:** Pi 1.7.0 extension API, TypeScript, Node 24 test runner, Nix Home Manager, terminal smoke test.

**Spec:** [Pi transcript design](../specs/2026-12-08-pi-transcript-design.md)

## Global Constraints

- Variant B: tinted prompt background, normal reply background, no «Ты» or `Pi` labels; preserve native Markdown, including code blocks.
- One textual status row per tool in collapsed mode, excluding Pi's native spacer and inline images. Leave existing inline images visible in both modes and leave interactive approval UI intact.
- Use native `Ctrl+O`; preserve expanded content, tool execution, and persisted session data. No Pi core patch or additional dependency.
- No raw logs, arbitrary parameters or model-generated summaries in the collapsed row. Prefer trustworthy metadata; unknown tools get the same compact layout.
- `home/pi/default.nix` already has unrelated local edits. Preserve them; do not activate Home Manager or commit those edits as part of this change.

## Review Focus

- Unknown tools and tools restored before an MCP connection still get a compact row (task 2, `unknown and resumed tools`).
- Nested calls, multi-tool batches and resumed results do not resurrect duplicate rows or hide individual calls (task 3).
- ANSI/control characters, credentials in arguments and query strings do not spill into the row (task 1, `sensitive metadata and width`).
- Failed/cancelled calls are never shown as success; replay restores completion without relying on replayed execution events (tasks 1–2).
- Native image and approval UI remain usable without reintroducing text output (task 3).

## Files

- `home/pi/compact-tool-row.ts`: summary formatting only.
- `home/pi/compact-tools.ts`: extension entry, tool lifecycle and collapsed/expanded rendering.
- `home/pi/compact-tools.test.ts`: Node tests for formatter and resolver, using fake renderer callbacks and fixtures.
- `home/pi/default.nix`: install the entry and its relative import together; wire appearance and renderer precedence.

### Task 1: Format a safe, single-line summary

**Interface:** `formatToolRow(row: ToolRow, width: number, measure: (text: string) => number): string`, with `ToolRow` containing `name: string`, `status: "running" | "success" | "error" | "cancelled"`, optional `label: string` and optional `summary: string`. `describeTool(name: string, args: unknown, details: unknown): Pick<ToolRow, "label" | "summary">` produces only reviewed fields.

- [ ] Add `node:test` cases in `home/pi/compact-tools.test.ts`: running/success/error/cancelled use respectively `…`, `✓`, `✗` and a distinct non-success marker; unknown tool with no metadata is exactly `✓ unknown_tool`; a Read fixture with path `home/pi/default.nix` and 38 trusted lines formats as `✓ Read · home/pi/default.nix · 38 строк`. Test Bash and `ctx_execute` exit-code fixtures, missing metadata and untrusted result text. In `sensitive metadata and width`, assert no input token, raw ANSI/control character, URL query or newline escapes into output, and a narrow row preserves its marker while fitting by terminal display width (include wide glyphs).
- [ ] Run `node --test home/pi/compact-tools.test.ts`; confirm it fails before the formatter exists.
- [ ] Implement both exports. Use explicit allowlisted fields, normalize tool names and sanitize to one line, drop sensitive arguments and unsupported fields rather than guessing. Omit unverified command strings, especially in Bash, unless a safe purpose is available. If no adapter can describe a tool, return no additional fields. Truncate in priority order: summary, label, name; never truncate away the marker while a cell is available.
- [ ] Re-run the Node test; all formatter tests must pass.

### Task 2: Apply the compact view to every tool

**Interface:** Default export `activate(pi: ExtensionAPI): void` in `home/pi/compact-tools.ts`; `createToolRenderer(toolName: string, native: ToolRenderers | undefined): ToolRenderers` uses Pi's installed `ToolRenderers` type and the task 1 exports.

- [ ] Add resolver tests to `home/pi/compact-tools.test.ts`. With fake renderers, assert collapsed call and result together produce exactly one non-blank text line, see running become success or error, and ensure the result body is hidden for a multi-line result. Test `unknown and resumed tools` with no native renderer and result replay without a start event. Assert expanded mode delegates to native call/result, or Pi's default rendering when native slots are missing, then returns to the compact view. Assert dropping a tool result into another tool's state does not affect its row.
- [ ] Run the test command; the new tests should fail before the resolver exists.
- [ ] Implement the resolver via `registerToolRenderer` without a name filter. Use row-local render context state to update one display component from `renderResult` (including replay), and no visible second text component when collapsed. Use Pi's width measurement. Respect `context.expanded`; keep native renderer-local state separate, and preserve Pi's missing-slot defaults when expanded. Leave Pi's image rendering and dialogs alone. Inspect installed `tool-execution.js` and run the live test in task 3 for wrapper/padding behavior that fakes cannot cover.
- [ ] Re-run `node --test home/pi/compact-tools.test.ts`; all tests must pass.

### Task 3: Wire the theme and renderer, and exercise an actual Pi session

**Files:** `home/pi/default.nix`; no product changes to the theme template unless the `mdHr` color needs adjusting.

- [ ] Replace inline `message-style.ts` and the old selective `compact-tools.ts`. Install the new entry plus formatter as one extension directory: place source `compact-tools.ts` at `index.ts` and `compact-tool-row.ts` beside it in the same Nix output. Pi discovers only `index.ts`; its relative import resolves to the sibling file. Keep `pi-open-tui` in `native` and verify the global resolver wins for tool calls. Stop `pi-pretty`'s `claudecode` grouping. Its default mode adds a prompt icon; disable that transform by using a verified configuration or removing the extension if no such configuration exists, after checking what other behavior would be lost. Do not paper over the icon by stripping user text. Use a dark tinted `userMessageBg` and normal readable `userMessageText`. Prefer native spacing over a divider injected into each streamed Markdown block.
- [ ] Run `nix-instantiate --parse home/pi/default.nix >/dev/null` and `node --test home/pi/compact-tools.test.ts`; expect exit 0. For a flake check, remember that new files must be visible to the evaluated source; use a filesystem `path:` input or an isolated worktree containing the intended files. Do not run `nixos-rebuild switch`.
- [ ] Open a disposable interactive Pi session with the built config or equivalent extension/theme links. Use a deterministic fixture extension for unknown tools, tuple/batch calls, a multiline result, an image, a running/failed call and a dialog if live providers or tools are unavailable. Exercise at least one real `ctx_*` call to confirm resolver precedence. Compare the narrow and normal-width TUI to B: prompt background, Markdown intact, no labels/prompt icon/`Done` group recap, one content row per tool. Verify `read`, `edit`, Bash, `ctx_*`, Web, `todo`, Inbox, `pretty_task_*`, `codemode` and a new MCP/extension tool via a fixture or the actual tool, identifying any not exercised. Do not send live Inbox messages or mutate project files just to test rendering.
- [ ] Press `Ctrl+O` twice, resume the session, confirm an actual inline image stays visible in an image-capable terminal, and confirm the dialog remains actionable. Capture a before/after screenshot for the Inbox. Report any live check not run separately from passing automated tests.
- [ ] Review the final diff and only commit if asked, isolating the feature from existing changes.
