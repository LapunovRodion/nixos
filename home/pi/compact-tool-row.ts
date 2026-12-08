export type ToolRow = {
  name: string;
  status: "running" | "success" | "error" | "cancelled";
  label?: string;
  summary?: string;
};

const markers = { running: "…", success: "✓", error: "✗", cancelled: "⊘" };
const titles = new Map(Object.entries({
  bash: "Bash", read: "Read", edit: "Edit", write: "Write", grep: "Grep",
  find: "Find", ls: "List", web_search: "Web", fetch_content: "Web",
  source_check: "Web", get_search_content: "Web", plannotator_inbox: "Inbox",
}));

function oneLine(text: string): string {
  return text.replace(/[\p{Cc}\p{Cf}\u2028\u2029]/gu, " ").replace(/\s+/gu, " ").trim();
}

export function formatToolRow(row: ToolRow, width: number, measure: (text: string) => number): string {
  if (width < 1) return "";
  const marker = markers[row.status];
  const title = oneLine((titles.get(row.name) ?? row.name).slice(0, 100)) || "tool";
  let line = `${marker} ${title}`;
  if (measure(line) > width) {
    line = marker;
    for (const ch of ` ${title}`) {
      if (measure(line + ch) > width) break;
      line += ch;
    }
    return line.trimEnd();
  }
  for (const value of [row.label, row.summary]) {
    if (!value) continue;
    const part = oneLine(value);
    if (part && measure(`${line} · ${part}`) <= width) line += ` · ${part}`;
  }
  return line;
}

function fields(value: unknown): Record<string, unknown> {
  return value && typeof value === "object" ? value as Record<string, unknown> : {};
}

function count(value: unknown): number | undefined {
  return typeof value === "number" && Number.isSafeInteger(value) && value >= 0 ? value : undefined;
}

function fileLabel(value: unknown): string | undefined {
  return typeof value === "string" && /^[\p{L}\p{N}._~/@-]{1,160}$/u.test(value) ? value : undefined;
}

const languages = new Map(Object.entries({
  python: "Python", shell: "shell", typescript: "TypeScript", javascript: "JavaScript",
}));

export function describeTool(name: string, args: unknown, details: unknown): Pick<ToolRow, "label" | "summary"> {
  const input = fields(args);
  const result = fields(details);
  if (["read", "write", "edit", "ls", "grep", "find"].includes(name)) {
    const label = fileLabel(input.path ?? input.file_path);
    const lines = name === "read" ? count(result.outputLines ?? fields(result.truncation).outputLines) : undefined;
    return { label, summary: lines === undefined ? undefined : `${lines} строк` };
  }
  if (name === "bash" || name === "ctx_execute" || name === "ctx_execute_file") {
    const exit = count(result.exitCode ?? result.exit_code);
    const command = typeof input.command === "string" ? input.command.trimStart() : "";
    const label = name === "bash"
      ? /^(nix flake check|nix build|git status|git diff|pytest|python3?|node|npm test)(?:[ \t]|$)/u.exec(command)?.[1]
      : typeof input.language === "string" ? languages.get(input.language) : undefined;
    return { label, summary: exit === undefined ? undefined : `код ${exit}` };
  }
  switch (name) {
    case "web_search": return { label: "search" };
    case "fetch_content": return { label: "fetch" };
    case "source_check": return { label: "verify source" };
    case "get_search_content": return { label: "results" };
    case "plannotator_inbox":
      if (input.action === "send_message" || input.action === "read_thread" || input.action === "search") return { label: input.action };
      break;
    case "todo":
      if (input.action === "create" || input.action === "update" || input.action === "list") return { label: input.action };
      break;
  }
  return {};
}
