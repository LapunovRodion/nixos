import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { lstatSync } from "node:fs";
import { resolve } from "node:path";

type Phase = "idle" | "planning" | "executing";
type Request = "enter" | "exit" | "status";
const readTools = new Set([
  "read", "find", "grep", "ls", "web_search", "memory_read", "memory_search", "ctx_search",
  "mcp__context7__resolve_library_id", "mcp__context7__query_docs",
]);

export default function (pi: ExtensionAPI) {
  let phase: Phase = "idle";

  async function plannotator(mode: Request) {
    const reported = await new Promise<Phase | undefined>((done) => {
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
    if (reported !== undefined) phase = reported;
    return reported;
  }

  const planPath = (ctx: ExtensionContext) => `.pi/plans/${ctx.sessionManager.getSessionId()}.md`;
  const showMode = (ctx: ExtensionContext) => ctx.ui.setStatus("nixos-mode", phase === "idle" ? "Auto" : undefined);

  pi.registerCommand("auto", {
    description: "Exit Plan and return to normal execution",
    async handler(_args, ctx) {
      if (await plannotator("exit") === "idle" || phase === "idle") showMode(ctx);
      else ctx.ui.notify("Cannot exit Plannotator Plan", "error");
    },
  });
  pi.registerCommand("plan", {
    description: "Plan and request approval in Plannotator",
    async handler(_args, ctx) {
      if (await plannotator("enter") !== "planning") {
        ctx.ui.notify("Cannot enter Plannotator Plan while it is executing or unavailable", "error");
        return;
      }
      showMode(ctx);
    },
  });

  pi.on("session_start", async (_event, ctx) => {
    if (!ctx.hasUI) return;
    await plannotator("status");
    showMode(ctx);
  });

  pi.on("before_agent_start", async (event, ctx) => {
    if (!ctx.hasUI) return;
    await plannotator("status");
    showMode(ctx);
    if (phase === "planning") {
      event.systemPromptOptions.promptGuidelines.push(
        `Write and submit your Plannotator plan only at ${planPath(ctx)}. Use the read-only tools to investigate.`,
      );
    } else {
      event.systemPromptOptions.promptGuidelines.push(
        "When your next step depends on a command that ends by itself, use pretty_task_bg_run with wait: true and without waitSeconds, then continue from its exit status and output. For an already running prerequisite, use pretty_task_bg_wait with timeoutSeconds: 600 and wait again if needed. Avoid polling logs unless you need to diagnose a problem or the user requests progress.",
      );
    }
  });

  pi.on("tool_call", async (event, ctx) => {
    if (!ctx.hasUI) return;
    await plannotator("status");
    if (phase !== "planning") return;
    if (readTools.has(event.toolName.replaceAll("-", "_"))) return;
    if (event.toolName === "fetch_content") {
      const urls = Array.isArray(event.input.urls) ? event.input.urls : [event.input.url];
      if (urls.length > 0 && urls.every((url) => typeof url === "string" && url.startsWith("https://"))) return;
    }
    if (["write", "edit", "plannotator_submit_plan"].includes(event.toolName)) {
      const path = event.input.path ?? event.input.filePath;
      if (typeof path === "string" && resolve(ctx.cwd, path) === resolve(ctx.cwd, planPath(ctx))) {
        const paths = [".pi", ".pi/plans", planPath(ctx)];
        if (paths.every((part) => !lstatSync(resolve(ctx.cwd, part), { throwIfNoEntry: false })?.isSymbolicLink())) return;
      }
    }
    return { block: true, reason: `Plan does not allow ${event.toolName} with these arguments.` };
  });
}
