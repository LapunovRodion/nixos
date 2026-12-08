import type { ExtensionAPI, ToolRenderers } from "@earendil-works/pi-coding-agent";
import { describeTool, formatToolRow, type ToolRow } from "./compact-tool-row.ts";

export type RenderContext = Parameters<NonNullable<ToolRenderers["renderCall"]>>[2];
type Component = ReturnType<NonNullable<ToolRenderers["renderCall"]>>;
type UI = {
  measure(text: string): number;
  text(text: string): Component;
  strip(text: string): string;
  imagePlaceholder(mime: string, data: string, show: boolean): string | undefined;
};
type RowState = {
  row?: ToolRow;
  native: Record<string, unknown>;
  call?: Component;
  result?: Component;
};

const empty: Component = { render: () => [], invalidate() {} };
const tone = { running: "warning", success: "success", error: "error", cancelled: "warning" } as const;

function stateFor(context: RenderContext): RowState {
  return context.state.compactTools ??= { native: {} };
}

function settledStatus(name: string, details: unknown, context: RenderContext): ToolRow["status"] {
  const data = (details ?? {}) as { cancelled?: unknown; exitCode?: unknown; exit_code?: unknown; calls?: { status?: unknown }[] };
  const calls = name === "codemode" && Array.isArray(data.calls) ? data.calls : [];
  const exit = data.exitCode ?? data.exit_code;
  if (data.cancelled === true) return "cancelled";
  if (context.isError || (typeof exit === "number" && exit !== 0) || calls.some(call => call?.status === "error")) return "error";
  return calls.some(call => call?.status === "cancelled") ? "cancelled" : "success";
}

export function createToolRenderer(name: string, native: ToolRenderers | undefined, ui: UI): ToolRenderers {
  return {
    // Pi picks the shell once; a self shell avoids a second padded tool card in the collapsed view.
    renderShell: "self",
    renderCall(args, theme, context) {
      const state = stateFor(context);
      if (context.expanded) {
        if (native?.renderCall) {
          return state.call = native.renderCall(args, theme, { ...context, state: state.native, lastComponent: state.call });
        }
        const params = args && Object.keys(args).length ? `\n${ui.strip(JSON.stringify(args, null, 2))}` : "";
        return ui.text(theme.fg("toolTitle", name) + params);
      }
      state.row = { name, status: context.isError ? "error" : context.isPartial ? "running" : "success", ...describeTool(name, args, undefined) };
      return {
        invalidate() {},
        render(width) {
          const row = state.row!;
          const pad = Math.max(0, Math.min(context.outputPad, width - 1));
          const text = formatToolRow(row, width - pad, ui.measure);
          if (!text) return [];
          return [" ".repeat(pad) + theme.fg(tone[row.status], text[0]) + theme.fg("toolTitle", text.slice(1))];
        },
      };
    },
    renderResult(result, options, theme, context) {
      const state = stateFor(context);
      if (context.expanded) {
        if (native?.renderResult) {
          return state.result = native.renderResult(result, options, theme, { ...context, state: state.native, lastComponent: state.result });
        }
        const text = result.content.map(block => block.type === "text"
          ? ui.strip(block.text)
          : ui.imagePlaceholder(block.mimeType, block.data, context.showImages)).filter(Boolean).join("\n");
        return text ? ui.text(theme.fg("toolOutput", text)) : empty;
      }
      state.row = {
        name,
        status: options.isPartial && !context.isError ? "running" : settledStatus(name, result.details, context),
        ...describeTool(name, context.args, options.isPartial ? undefined : result.details),
      };
      return empty;
    },
  };
}

export default async function activate(pi: ExtensionAPI): Promise<void> {
  const { Text, visibleWidth, stripTerminalSequences, getCapabilities, getImageDimensions, imageFallback } = await import("@earendil-works/pi-tui");
  const ui: UI = {
    measure: visibleWidth,
    text: text => new Text(text, 0, 0),
    strip: text => stripTerminalSequences(text).replace(/[\x00-\x08\x0b-\x1f\x7f-\x9f]/gu, ""),
    imagePlaceholder: (mime, data, show) => show && getCapabilities().images
      ? undefined
      : imageFallback(mime, getImageDimensions(data, mime) ?? undefined),
  };
  pi.registerToolRenderer((name, next) => createToolRenderer(name, next(), ui));
}
