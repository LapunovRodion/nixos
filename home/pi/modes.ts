import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { lstatSync } from "node:fs";
import { resolve } from "node:path";

type Phase = "idle" | "planning" | "executing";
type Request = "enter" | "exit" | "status";
const stateEntry = "nixos-discuss";
const readTools = new Set([
  "read", "find", "grep", "ls", "web_search", "memory_read", "memory_search", "ctx_search",
  "mcp__context7__resolve_library_id", "mcp__context7__query_docs",
]);
const browserReadTools = new Set([
  "mcp__playwright__browser_snapshot", "mcp__playwright__browser_take_screenshot",
  "mcp__playwright__browser_console_messages", "mcp__playwright__browser_network_requests",
  "mcp__playwright__browser_network_request", "mcp__playwright__browser_wait_for",
  "mcp__kitesurf__list_pages", "mcp__kitesurf__select_page", "mcp__kitesurf__take_snapshot",
  "mcp__kitesurf__take_screenshot", "mcp__kitesurf__list_console_messages",
  "mcp__kitesurf__get_console_message", "mcp__kitesurf__list_network_requests",
  "mcp__kitesurf__get_network_request", "mcp__kitesurf__wait_for",
]);

function canBrowse(tool: string, input: Record<string, unknown>) {
  if (tool === "tool_search") return true;
  if (tool === "mcp__playwright__browser_tabs") return input.action === "list" || input.action === "select";
  if (tool === "mcp__playwright__browser_navigate" || tool === "mcp__kitesurf__navigate_page") {
    const url = typeof input.url === "string" ? URL.parse(input.url) : null;
    return (url?.protocol === "http:" || url?.protocol === "https:")
      && (input.type === undefined || input.type === "url")
      && Object.keys(input).every((key) => ["url", "type", "timeout"].includes(key));
  }
  return browserReadTools.has(tool)
    && ["filename", "filePath", "requestFilePath", "responseFilePath"].every((key) => input[key] === undefined);
}

export default function (pi: ExtensionAPI) {
  let discuss = true;

  function plannotator(mode: Request): Promise<Phase | undefined> {
    return new Promise((done) => {
      const timer = setTimeout(() => done(undefined), 500);
      pi.events.emit("plannotator:request", {
        requestId: `nixos-${mode}`,
        action: "plan-mode",
        payload: { mode },
        respond(reply: { status: string; result?: { phase: Phase } }) {
          clearTimeout(timer);
          done(reply.status === "handled" ? reply.result?.phase : undefined);
        },
      });
    });
  }

  const planPath = (ctx: ExtensionContext) => `.pi/plans/${ctx.sessionManager.getSessionId()}.md`;

  function setDiscuss(value: boolean, ctx: ExtensionContext) {
    discuss = value;
    pi.appendEntry(stateEntry, value);
    ctx.ui.setStatus("nixos-mode", value ? "Discuss" : "Auto");
  }

  pi.registerCommand("discuss", {
    description: "Discuss with read-only tools",
    async handler(_args, ctx) {
      if (await plannotator("exit") === "idle") setDiscuss(true, ctx);
      else ctx.ui.notify("Plannotator is unavailable", "error");
    },
  });
  pi.registerCommand("auto", {
    description: "Allow project changes and command execution",
    async handler(_args, ctx) {
      if (await plannotator("exit") === "idle") setDiscuss(false, ctx);
      else ctx.ui.notify("Plannotator is unavailable", "error");
    },
  });
  pi.registerCommand("plan", {
    description: "Plan and request approval in Plannotator",
    async handler(_args, ctx) {
      if (await plannotator("enter") !== "planning") {
        ctx.ui.notify("Cannot enter Plannotator Plan while it is executing or unavailable", "error");
        return;
      }
      setDiscuss(false, ctx);
      ctx.ui.setStatus("nixos-mode", undefined);
    },
  });

  pi.on("session_start", (_event, ctx) => {
    if (!ctx.hasUI) return;
    const entry = ctx.sessionManager.getBranch().findLast(
      (item) => item.type === "custom" && item.customType === stateEntry,
    );
    discuss = entry?.type === "custom" ? entry.data !== false : true;
    ctx.ui.setStatus("nixos-mode", discuss ? "Discuss" : "Auto");
  });

  pi.on("before_agent_start", async (event, ctx) => {
    if (!ctx.hasUI) return;
    const phase = await plannotator("status");
    ctx.ui.setStatus("nixos-mode", phase === "idle" ? discuss ? "Discuss" : "Auto" : undefined);
    if (phase === "planning") {
      event.systemPromptOptions.promptGuidelines.push(
        `Write and submit your Plannotator plan only at ${planPath(ctx)}. Use the read-only tools to investigate.`,
      );
    } else if (phase !== "executing" && (discuss || phase === undefined)) {
      event.systemPromptOptions.promptGuidelines.push(
        "Discuss the request with the user. Read and research as needed. Use tool_search to find Playwright or Kitesurf tools for opening HTTP(S) URLs and inspecting pages. Do not interact with page controls, write project files, delegate work, or draft a plan.",
      );
    } else {
      event.systemPromptOptions.promptGuidelines.push(
        "When your next step depends on a command that ends by itself, use pretty_task_bg_run with wait: true and without waitSeconds, then continue from its exit status and output. For an already running prerequisite, use pretty_task_bg_wait with timeoutSeconds: 600 and wait again if needed. Avoid polling logs unless you need to diagnose a problem or the user requests progress.",
      );
    }
  });

  pi.on("tool_call", async (event, ctx) => {
    if (!ctx.hasUI) return;
    const phase = await plannotator("status");
    if (phase === "executing" || (phase === "idle" && !discuss)) return;
    const tool = event.toolName.replaceAll("-", "_");
    if (readTools.has(tool) || (phase !== "planning" && canBrowse(tool, event.input))) return;
    if (event.toolName === "fetch_content") {
      const urls = Array.isArray(event.input.urls) ? event.input.urls : [event.input.url];
      if (urls.length > 0 && urls.every((url) => typeof url === "string" && url.startsWith("https://"))) return;
    }
    if (phase === "planning" && ["write", "edit", "plannotator_submit_plan"].includes(event.toolName)) {
      const path = event.input.path ?? event.input.filePath;
      if (typeof path === "string" && resolve(ctx.cwd, path) === resolve(ctx.cwd, planPath(ctx))) {
        const paths = [".pi", ".pi/plans", planPath(ctx)];
        if (paths.every((part) => !lstatSync(resolve(ctx.cwd, part), { throwIfNoEntry: false })?.isSymbolicLink())) return;
      }
    }
    return { block: true, reason: `${phase === "planning" ? "Plan" : "Discuss"} does not allow ${event.toolName} with these arguments.` };
  });
}
