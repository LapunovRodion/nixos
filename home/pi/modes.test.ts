import assert from "node:assert/strict";
import { test } from "node:test";
import modes from "./modes.ts";

test("Discuss and Plannotator planning restrict execution while Auto permits it", async () => {
  const handlers = new Map();
  const commands = new Map();
  let phase = "idle";
  const ctx = {
    hasUI: true,
    cwd: "/tmp",
    sessionManager: { getBranch: () => [], getSessionId: () => "test-session" },
    ui: { notify() {}, setStatus() {} },
  };
  modes({
    on(name, handler) { handlers.set(name, handler); },
    registerCommand(name, command) { commands.set(name, command.handler); },
    appendEntry() {},
    events: {
      emit(_channel, request) {
        if (request.payload.mode === "enter") phase = "planning";
        if (request.payload.mode === "exit") phase = "idle";
        request.respond({ status: "handled", result: { phase } });
      },
    },
  });
  const call = (toolName, input = {}) => handlers.get("tool_call")({ toolName, input }, ctx);
  const use = (name) => commands.get(name)("", ctx);
  await handlers.get("session_start")({}, ctx);
  assert.equal(await call("read"), undefined);
  assert.equal((await call("bash")).block, true);
  assert.equal((await call("write", { path: "plan.md" })).block, true);
  const url = "https://example.com/docs";
  for (const [tool, args] of [
    ["tool_search", { query: "browser snapshot" }],
    ["mcp__playwright__browser_navigate", { url }],
    ["mcp__playwright__browser_tabs", { action: "select", index: 0 }],
    ["mcp__playwright__browser_snapshot", {}],
    ["mcp__playwright__browser_take_screenshot", { fullPage: true }],
    ["mcp__kitesurf__navigate_page", { type: "url", url }],
    ["mcp__kitesurf__take_screenshot", {}],
  ] as const) {
    assert.equal(await call(tool, args), undefined, tool);
  }
  for (const [tool, args] of [
    ["mcp__playwright__browser_click", {}],
    ["mcp__playwright__browser_type", { text: "edit" }],
    ["mcp__playwright__browser_tabs", { action: "close", index: 0 }],
    ["mcp__playwright__browser_navigate", { url: "file:///tmp/plan.md" }],
    ["mcp__playwright__browser_navigate", { url: "javascript:void(0)" }],
    ["mcp__playwright__browser_take_screenshot", { filename: "report.png" }],
    ["mcp__kitesurf__take_snapshot", { filePath: "report.txt" }],
    ["mcp__kitesurf__get_network_request", { responseFilePath: "body.txt" }],
    ["mcp__kitesurf__navigate_page", { url, initScript: "void 0" }],
    ["mcp__kitesurf__navigate_page", { type: "reload", url }],
    ["mcp__kitesurf__evaluate_script", { function: "() => 0" }],
    ["codemode", {}],
  ] as const) {
    assert.equal((await call(tool, args))?.block, true, tool);
  }
  await use("plan");
  assert.equal((await call("mcp__playwright__browser_snapshot")).block, true);
  assert.equal(await call("plannotator_submit_plan", { filePath: ".pi/plans/test-session.md" }), undefined);
  assert.equal(await call("write", { path: ".pi/plans/test-session.md" }), undefined);
  assert.equal((await call("write", { path: "README.md" })).block, true);
  assert.equal((await call("ctx_execute")).block, true);
  assert.equal((await call("subagent")).block, true);
  phase = "executing";
  assert.equal(await call("bash"), undefined);
  await use("discuss");
  assert.equal((await call("mcp__playwright__browser_click")).block, true);
  await use("auto");
  assert.equal(await call("bash"), undefined);
});
