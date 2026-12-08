import assert from "node:assert/strict";
import { test } from "node:test";
import { describeTool, formatToolRow } from "./compact-tool-row.ts";
import { createToolRenderer, type RenderContext } from "./compact-tools.ts";

const width = (text: string) => [...text].reduce((n, ch) => n + (ch === "界" ? 2 : 1), 0);
const format = (name: string, args?: unknown, details?: unknown) =>
  formatToolRow({ name, status: "success", ...describeTool(name, args, details) }, 100, width);

test("compact rows for known and unknown tools", () => {
  assert.equal(format("unknown_tool"), "✓ unknown_tool");
  assert.equal(format("read", { path: "home/pi/default.nix" }, { outputLines: 38 }), "✓ Read · home/pi/default.nix · 38 строк");
  assert.equal(format("bash", { command: "nix flake check --no-build" }, { exit_code: 0 }), "✓ Bash · nix flake check · код 0");
  assert.equal(format("ctx_execute", { language: "python", code: "print('hidden')" }, { exitCode: 0 }), "✓ ctx_execute · Python · код 0");
  assert.equal(format("ctx_search", { queries: ["private query"] }), "✓ ctx_search");
  assert.equal(format("plannotator_inbox", { action: "send_message", body: "private body" }), "✓ Inbox · send_message");
});

test("status distinguishes running, failure and cancellation", () => {
  for (const [status, marker] of [["running", "…"], ["error", "✗"], ["cancelled", "⊘"]] as const) {
    assert.equal(formatToolRow({ name: "unknown_tool", status }, 1, width), marker);
  }
});

test("sensitive metadata and width", () => {
  assert.equal(format("bash", { command: "curl https://example.com/?token=hidden" }, { stdout: "secret" }), "✓ Bash");
  assert.equal(format("read", { path: "https://example.com/?token=hidden" }), "✓ Read");
  assert.equal(format("fetch_content", { url: "https://example.com/?token=hidden", prompt: "secret" }), "✓ Web · fetch");
  assert.equal(format("unknown_tool", { token: "secret" }, { text: "SECRET\n\x1b[31m" }), "✓ unknown_tool");
  const row = formatToolRow({ name: "界界界", status: "error", label: "界界", summary: "long" }, 5, width);
  assert.ok(row.startsWith("✗"));
  assert.ok(width(row) <= 5);
  assert.ok(!/[\n\x1b]/u.test(formatToolRow({ status: "success", name: "tool\x1b\nname" }, 80, width)));
});

const component = (text: string) => ({ render: () => text.split("\n"), invalidate() {} });
const ui = {
  measure: width, text: component, strip: (text: string) => text,
  imagePlaceholder: (mime: string, _data: string, show: boolean) => show ? undefined : `[Image: ${mime}]`,
};
const theme = { fg: (_: string, value: string) => value } as Parameters<NonNullable<ReturnType<typeof createToolRenderer>["renderCall"]>>[1];
const context = (flags: Partial<RenderContext> = {}) => ({
  args: {}, state: {}, outputPad: 0, expanded: false, isPartial: true, isError: false, ...flags,
}) as RenderContext;
const result = { content: [{ type: "text" as const, text: "full\noutput" }], details: {} };

test("unknown and resumed tools show one row without leaking the result", () => {
  const renderer = createToolRenderer("mcp__test__tool", undefined, ui);
  const saved = context({ isPartial: false });
  const call = renderer.renderCall!({}, theme, saved);
  const out = renderer.renderResult!(result, { expanded: false, isPartial: false }, theme, saved);
  assert.deepEqual([...call.render(80), ...out.render(80)], ["✓ mcp__test__tool"]);
  const run = context();
  const pending = renderer.renderCall!({}, theme, run);
  assert.deepEqual(pending.render(80), ["… mcp__test__tool"]);
  renderer.renderResult!(result, { expanded: false, isPartial: false }, theme, { ...run, isError: true, isPartial: false });
  assert.deepEqual(pending.render(80), ["✗ mcp__test__tool"]);
  assert.deepEqual(call.render(80), ["✓ mcp__test__tool"]);
  const expanded = { ...saved, expanded: true };
  assert.deepEqual(renderer.renderResult!(result, { expanded: true, isPartial: false }, theme, expanded).render(80), ["full", "output"]);
});

test("expanded image-only results keep a placeholder when inline images are unavailable", () => {
  const renderer = createToolRenderer("mcp__test__image", undefined, ui);
  const image = { content: [{ type: "image" as const, mimeType: "image/png", data: "fixture" }], details: {} };
  const options = { expanded: true, isPartial: false };
  assert.deepEqual(renderer.renderResult!(image, options, theme, context({ expanded: true, showImages: false })).render(80), ["[Image: image/png]"]);
  assert.deepEqual(renderer.renderResult!(image, options, theme, context({ expanded: true, showImages: true })).render(80), []);
});

test("expanded mode preserves native renderers and their local state", () => {
  const nativeCall = component("native call");
  const nativeResult = component("native result");
  const renderer = createToolRenderer("read", {
    renderCall(_args, _theme, ctx) { assert.notEqual(ctx.state, saved.state); return nativeCall; },
    renderResult(_result, _options, _theme, ctx) { assert.notEqual(ctx.state, saved.state); return nativeResult; },
  }, ui);
  const saved = context({ expanded: true, isPartial: false });
  assert.equal(renderer.renderCall!({}, theme, saved), nativeCall);
  assert.equal(renderer.renderResult!(result, { expanded: true, isPartial: false }, theme, saved), nativeResult);
  const collapsed = { ...saved, expanded: false };
  const call = renderer.renderCall!({}, theme, collapsed);
  const out = renderer.renderResult!(result, { expanded: false, isPartial: false }, theme, collapsed);
  assert.deepEqual([...call.render(80), ...out.render(80)], ["✓ Read"]);
});
