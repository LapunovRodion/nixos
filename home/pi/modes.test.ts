import assert from "node:assert/strict";
import { test } from "node:test";
import modes from "./modes.ts";

function setup(initialPhase = "idle") {
  const handlers = new Map();
  const commands = new Map();
  const notifications: string[] = [];
  let phase = initialPhase;
  let available = true;
  let status: string | undefined;
  const ctx = {
    hasUI: true,
    cwd: "/tmp",
    sessionManager: {
      getBranch: () => [{ type: "custom", customType: "nixos-discuss", data: true }],
      getSessionId: () => "test-session",
    },
    ui: {
      notify(message: string) { notifications.push(message); },
      setStatus(_key: string, value: string | undefined) { status = value; },
    },
  };
  modes({
    on(name, handler) { handlers.set(name, handler); },
    registerCommand(name, command) { commands.set(name, command.handler); },
    events: {
      emit(_channel, request) {
        if (!available) return request.respond({ status: "unhandled" });
        if (request.payload.mode === "enter" && phase !== "executing") phase = "planning";
        if (request.payload.mode === "exit" && phase !== "executing") phase = "idle";
        request.respond({ status: "handled", result: { phase } });
      },
    },
  });
  return {
    start: () => handlers.get("session_start")({}, ctx),
    call: (toolName: string, input = {}) => handlers.get("tool_call")({ toolName, input }, ctx),
    use: (name: string) => commands.get(name)("", ctx),
    commands,
    notifications,
    setPhase: (value: string) => { phase = value; },
    disconnect: () => { available = false; },
    status: () => status,
  };
}

test("Auto is the startup mode even for old Discuss sessions", async () => {
  const pi = setup();
  await pi.start();
  assert.equal(pi.status(), "Auto");
  assert.equal(pi.commands.has("discuss"), false);
  assert.equal(await pi.call("bash"), undefined);
  assert.equal(await pi.call("write", { path: "README.md" }), undefined);
  assert.equal(await pi.call("subagent"), undefined);
});

test("Plan only permits research and editing or submitting the session plan", async () => {
  const pi = setup();
  await pi.use("plan");
  assert.equal(pi.status(), undefined);
  assert.equal(await pi.call("read"), undefined);
  assert.equal(await pi.call("plannotator_submit_plan", { filePath: ".pi/plans/test-session.md" }), undefined);
  assert.equal(await pi.call("write", { path: ".pi/plans/test-session.md" }), undefined);
  assert.equal((await pi.call("write", { path: "README.md" })).block, true);
  assert.equal((await pi.call("ctx_execute")).block, true);
  assert.equal((await pi.call("subagent")).block, true);
  pi.setPhase("executing");
  assert.equal(await pi.call("bash"), undefined);
  pi.setPhase("planning");
  await pi.use("auto");
  assert.equal(pi.status(), "Auto");
  assert.equal(await pi.call("bash"), undefined);
});

test("Unavailability does not block Auto or silently lift a known Plan restriction", async () => {
  const auto = setup();
  auto.disconnect();
  await auto.start();
  assert.equal(auto.status(), "Auto");
  assert.equal(await auto.call("bash"), undefined);

  const plan = setup("planning");
  await plan.start();
  plan.disconnect();
  await plan.use("auto");
  assert.equal(plan.status(), undefined);
  assert.equal(plan.notifications.length, 1);
  assert.equal((await plan.call("bash")).block, true);
});
