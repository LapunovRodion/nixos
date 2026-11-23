import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function (pi: ExtensionAPI) {
  pi.registerMcpServer("context7", {
    url: "https://mcp.context7.com/mcp",
    exposure: "direct",
    description: "Current library and framework documentation",
  });

  pi.on("session_start", (_event, ctx) => {
    const hasThemeFlag = process.argv.some(
      (arg) => arg === "--use-theme" || arg.startsWith("--use-theme="),
    );
    if (ctx.hasUI && !hasThemeFlag && !pi.getSettings().theme && ctx.ui.getTheme("noctalia")) {
      ctx.ui.setTheme("noctalia");
    }
  });
}
