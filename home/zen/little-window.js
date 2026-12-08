// External links must bypass Zen's cold-start path, which opens a regular window first.
(() => {
  const contract = "@local/zen-little-window-handler;1";
  const handler = {
    QueryInterface: ChromeUtils.generateQI(["nsICommandLineHandler"]),
    helpInfo: "  --little-window <URLs> Open links directly in Little Zen.\n",
    handle(commandLine) {
      const index = commandLine.findFlag("little-window", false);
      if (index < 0) return;
      commandLine.removeArguments(index, index);
      // A desktop-menu launch without URLs should still open the full browser.
      if (index === commandLine.length) return;

      commandLine.preventDefault = true;
      const argumentsToOpen = [];
      while (index < commandLine.length) {
        argumentsToOpen.push(commandLine.getArgument(index));
        commandLine.removeArguments(index, index);
      }
      const urls = argumentsToOpen.map(argument => {
        if (!/^(?:https?:\/\/|file:\/\/|\/)/i.test(argument)) {
          throw new Error("Little Zen requires an absolute web URL or file path");
        }
        const uri = commandLine.resolveURI(argument);
        if (!["http", "https", "file"].includes(uri.scheme)) {
          throw new Error("Little Zen only accepts HTTP(S) links and local files");
        }
        return uri.spec;
      });
      const { ZenLittleWindow } = ChromeUtils.importESModule(
        "resource:///modules/zen/littlewindow/ZenLittleWindow.sys.mjs"
      );
      for (const url of urls) {
        ZenLittleWindow.open({ url, fromAnotherApplication: true });
      }
    },
  };
  Components.manager.QueryInterface(Components.interfaces.nsIComponentRegistrar).registerFactory(
    Components.ID("{5cb4e4c2-7b96-43b0-8458-9ac3a6400588}"),
    "Little Zen link handler",
    contract,
    {
      QueryInterface: ChromeUtils.generateQI(["nsIFactory"]),
      createInstance(iid) { return handler.QueryInterface(iid); },
    }
  );
  Services.catMan.addCategoryEntry("command-line-handler", "a-zen-little-window", contract, false, true);
})();
