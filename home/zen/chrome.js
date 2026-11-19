// Доработки окна Zen для управления с клавиатуры:
//   F1          — шпаргалка хоткеев;
//   номера 1…9  — на вкладках в сайдбаре, под Alt+1…8 / Alt+9;
//   Ctrl+Alt+J  — подсказки-буквы на вкладках, прыжок на любую.
//
// Вставляется текстом в autoconfig (extraPrefsFiles в modules/common.nix) и
// выполняется на каждое окно браузера; window и document даёт обёртка там же.
(() => {
  const gBrowser = window.gBrowser;
  const HTML = "http://www.w3.org/1999/xhtml";
  const el = (tag, css, text) => {
    const e = document.createElementNS(HTML, tag);
    if (css) e.style.cssText = css;
    if (text != null) e.textContent = text;
    return e;
  };

  // <command> + <key> в своих наборах: Gecko подхватывает key только при
  // вставке keyset в дерево, а key без command молча игнорирует. Свой id —
  // бинд виден и меняется в about:keyboard.
  const commandset = document.createXULElement("commandset");
  const keyset = document.createXULElement("keyset");
  const addKey = (id, attrs, fn) => {
    const command = document.createXULElement("command");
    command.id = "cmd_" + id;
    command.addEventListener("command", fn);
    commandset.append(command);
    const key = document.createXULElement("key");
    key.id = id;
    for (const [k, v] of Object.entries(attrs)) key.setAttribute(k, v);
    key.setAttribute("command", command.id);
    // reserved: браузер ловит клавишу сам, до страницы. Иначе при фокусе на
    // сайте команда шла по ответному событию от страницы и запаздывала,
    // а сайт (или Tridactyl) мог клавишу съесть.
    key.setAttribute("reserved", "true");
    keyset.append(key);
  };

  // Слой поверх окна; клавиатуру забирает себе, пока открыт. Один на окно:
  // тот же хоткей повторно его закрывает.
  //
  // НЕ закрывать по blur: если фокус был на странице, она асинхронно
  // возвращает его себе сразу после открытия — слой закрывался через раз.
  // По той же причине фокус берём ещё раз на следующем кадре.
  let current = null;
  const overlay = (css, onKey, onClose) => {
    const layer = el("div", "position:fixed;inset:0;z-index:2147483647;outline:none;" + css);
    layer.tabIndex = -1;
    const close = () => {
      if (current?.layer != layer) return;
      current = null;
      layer.remove();
      onClose?.();
      gBrowser.selectedBrowser.focus();
    };
    layer.addEventListener("keydown", e => {
      e.preventDefault();
      e.stopPropagation();
      if (e.key == "Escape") close(); else onKey(e, close);
    }, true);
    layer.addEventListener("click", close);
    document.documentElement.append(layer);
    current = { layer, close };
    layer.focus();
    window.requestAnimationFrame(() => current?.layer == layer && layer.focus());
    return current;
  };
  const toggle = open => () => current ? current.close() : open();

  // ---------------------------------------------------------------- номера
  // Alt+N у Firefox считает gBrowser.visibleTabs — вкладки ТЕКУЩЕГО
  // воркспейса (Essentials и закреплённые первыми). Вкладки других
  // воркспейсов при этом остаются в раскладке, поэтому CSS-счётчик сбился
  // бы — номера ставит JS атрибутом, рисует transparent.css.
  let pending = 0;
  const renumber = () => {
    pending = 0;
    for (const e of document.querySelectorAll(".tab-content[data-zen-n]")) {
      e.removeAttribute("data-zen-n");
    }
    const tabs = gBrowser.visibleTabs;
    const mark = (tab, n) => tab.querySelector(".tab-content")?.setAttribute("data-zen-n", n);
    tabs.slice(0, 8).forEach((tab, i) => mark(tab, i + 1));
    if (tabs.length > 8) mark(tabs.at(-1), 9);
  };
  const schedule = () => pending ||= window.setTimeout(renumber, 50);
  for (const ev of ["TabOpen", "TabClose", "TabMove", "TabSelect", "TabPinned",
                    "TabUnpinned", "TabShow", "TabHide"]) {
    gBrowser.tabContainer.addEventListener(ev, schedule);
  }
  // Смена воркспейса не шлёт событий вкладок.
  window.addEventListener("ZenWorkspacesUIUpdate", schedule);
  schedule();

  // ------------------------------------------------------------- подсказки
  // Буквы по ФИЗИЧЕСКИМ клавишам (e.code), так что работает и на русской
  // раскладке. До 9 вкладок — одна буква, больше — две.
  const ALPHA = "asdfghjkl";
  const tabHints = async () => {
    // В compact-режиме сайдбар спрятан — показать на время подсказок.
    const toolbox = document.getElementById("navigator-toolbox");
    const reveal = window.gZenCompactModeManager?.preference && !toolbox.hasAttribute("zen-user-show");
    if (reveal) {
      toolbox.setAttribute("zen-user-show", "true");
      // ponytail: ждём конец анимации выезда таймером, а не transitionend.
      await new Promise(r => window.setTimeout(r, 300));
    }
    // Только вкладки, которые видно: прокрученные за край сайдбара не берём.
    const tabs = gBrowser.visibleTabs.filter(tab => {
      const r = tab.getBoundingClientRect();
      const clip = (tab.closest("arrowscrollbox") ?? toolbox).getBoundingClientRect();
      return r.height > 0 && r.top >= clip.top - 1 && r.bottom <= clip.bottom + 1;
    });
    const labels = tabs.length <= ALPHA.length
      ? [...ALPHA]
      : [...ALPHA].flatMap(a => [...ALPHA].map(b => a + b));
    let typed = "";
    const hints = [];
    const { layer } = overlay("", (e, close) => {
      // Повторный Ctrl+Alt+J закрывает; прочие сочетания не буквы.
      if (e.ctrlKey || e.altKey) return e.code == "KeyJ" && close();
      if (e.key == "Backspace") typed = typed.slice(0, -1);
      else if (/^Key[A-Z]$/.test(e.code)) typed += e.code.slice(3).toLowerCase();
      else return;
      const hit = hints.find(h => h.label == typed);
      if (hit) {
        gBrowser.selectedTab = hit.tab;
        close();
        return;
      }
      for (const h of hints) h.span.style.display = h.label.startsWith(typed) ? "" : "none";
      if (!hints.some(h => h.label.startsWith(typed))) close();
    }, () => reveal && toolbox.removeAttribute("zen-user-show"));
    tabs.forEach((tab, i) => {
      if (!labels[i]) return;
      const r = tab.getBoundingClientRect();
      const span = el("span",
        "position:fixed;padding:1px 6px;border-radius:6px;" +
        "font:bold 12px monospace;text-transform:uppercase;" +
        "background:var(--primary, #8af);color:var(--base, #000);" +
        "left:" + (r.left + 4) + "px;top:" + (r.top + r.height / 2 - 9) + "px;",
        labels[i]);
      hints.push({ tab, span, label: labels[i] });
      layer.append(span);
    });
  };

  // ------------------------------------------------------------ шпаргалка
  // Клавиши не захардкожены: подпись берётся с живого <key> по id, поэтому
  // шпаргалка совпадает с тем, что реально стоит (customKeys.json,
  // about:keyboard). Пустые бинды пропускаются. Строка без id — текст как есть.
  const SECTIONS = [
    ["Навигация", [
      ["Шпаргалка", "noctalia-cheatsheet-key"],
      ["Прыжок на вкладку по буквам", "noctalia-tabhints-key"],
      ["Вкладка 1…8 / последняя", null, "Alt+1…8 / Alt+9"],
      ["Поиск по вкладкам", "key_searchTabs"],
      ["Следующая / по истории", null, "Ctrl+Tab"],
      ["Адресная строка", null, "Ctrl+L"],
      ["Фокус: адрес ↔ страница", null, "F6"],
    ]],
    ["Вкладки", [
      ["Новая", "key_newNavigatorTab"],
      ["Закрыть", "key_close"],
      ["Вернуть закрытую", "key_restoreLastClosedTabOrWindowOrSession"],
      ["Закрепить / открепить", "zen-toggle-pin-tab"],
      ["Дублировать", "zen-duplicate-tab"],
      ["Закрыть незакреплённые", "zen-close-all-unpinned-tabs"],
      ["Закреплённую — на исходный URL", "zen-pinned-tab-reset-shortcut"],
      ["Окно без синхронизации", "zen-new-unsynced-window"],
      ["Little Zen", "zen-new-little-window"],
    ]],
    // Glance открывается мышью (zen.glance.activation-method = alt).
    ["Glance", [
      ["Открыть ссылку в Glance", null, "Alt+клик"],
      ["Развернуть во вкладку", "zen-glance-expand"],
      ["Закрыть", null, "Esc"],
    ]],
    ["Воркспейсы", [
      ["Воркспейс 1…5", "zen-workspace-switch-1", null, "…5"],
      ["Следующий", "zen-workspace-forward"],
      ["Предыдущий", "zen-workspace-backward"],
      ["Создать", "zen-workspace-create"],
    ]],
    // Вертикально/горизонтально/сеткой берут выделенные вкладки.
    ["Сплит", [
      ["Выделить вкладки", null, "Ctrl+клик"],
      ["Пустой сплит", "zen-new-empty-split-view"],
      ["Вертикально", "zen-split-view-vertical"],
      ["Горизонтально", "zen-split-view-horizontal"],
      ["Сеткой", "zen-split-view-grid"],
      ["Разъединить", "zen-split-view-unsplit"],
    ]],
    ["Вид и страница", [
      ["Compact-режим", "zen-compact-mode-toggle"],
      ["Показать сайдбар", "zen-compact-mode-show-sidebar"],
      ["Сайдбар вкл/выкл", "zen-toggle-sidebar"],
      ["Библиотека", "zen-library-toggle"],
      ["Поиск", "key_search"],
      ["Найти на странице", "key_find"],
      ["Назад", "goBackKb"],
      ["Вперёд", "goForwardKb"],
      ["Копировать URL", "zen-copy-url"],
      ["Копировать URL в Markdown", "zen-copy-url-markdown"],
    ]],
    // Tridactyl — только на страницах (не about:*), бинды по умолчанию,
    // свои — в home/tridactyl/tridactylrc.
    ["Tridactyl: вкладки", [
      ["Список вкладок / всех окон", null, "b / B"],
      ["Пред. / след.", null, "J / K"],
      ["Первая / последняя / №N", null, "g0 / g$ / Ngt"],
      ["Новая / открыть здесь", null, "t / o"],
      ["Закрыть / вернуть", null, "d / u"],
      ["Сдвинуть", null, "<< / >>"],
      ["Закрепить / звук", null, "Alt+P / Alt+M"],
    ]],
    ["Tridactyl: страница", [
      ["Ссылки / в фоне", null, "f / F"],
      ["Скролл", null, "h j k l, gg / G"],
      ["Полстраницы", null, "Ctrl+U / Ctrl+D"],
      ["Назад / вперёд", null, "H / L"],
      ["В поле ввода / поле в nvim", null, "gi / Ctrl+I"],
      ["Копировать URL", null, "yy"],
      ["Пропускать все клавиши", null, "Shift+Insert"],
      ["Командная строка", null, ":"],
    ]],
  ];

  const { ShortcutUtils } = ChromeUtils.importESModule(
    "resource://gre/modules/ShortcutUtils.sys.mjs"
  );
  const cheatsheet = () => {
    const { layer } = overlay(
      "display:flex;align-items:center;justify-content:center;" +
      "background:color-mix(in srgb, var(--base, #000) 60%, transparent);",
      // Слой держит фокус и глотает клавиши — свой F1 закрывает сам.
      (e, close) => e.key == "F1" && close());
    const box = el("div",
      "background:var(--surface, #222);color:var(--text, #eee);" +
      "border:1px solid var(--outline, #555);border-radius:16px;" +
      "padding:20px 28px;max-height:85vh;overflow:auto;" +
      "column-count:3;column-gap:40px;font:13px system-ui;");
    for (const [title, rows] of SECTIONS) {
      const sec = el("div", "break-inside:avoid;margin-bottom:16px;min-width:240px;");
      sec.append(el("div",
        "color:var(--primary, #8af);font-weight:600;margin-bottom:6px;", title));
      for (const [label, id, text, suffix] of rows) {
        const keyEl = id && document.getElementById(id);
        const shown = text ?? (keyEl ? ShortcutUtils.prettifyShortcut(keyEl) : "");
        if (!shown) continue;
        const row = el("div", "display:flex;justify-content:space-between;gap:24px;padding:2px 0;");
        row.append(el("span", "", label),
          el("span", "color:var(--secondary, #fc8);font-family:monospace;", shown + (suffix ?? "")));
        sec.append(row);
      }
      box.append(sec);
    }
    layer.append(box);
  };

  addKey("noctalia-cheatsheet-key", { keycode: "VK_F1" }, toggle(cheatsheet));
  addKey("noctalia-tabhints-key", { key: "J", modifiers: "accel,alt" }, toggle(tabHints));
  document.documentElement.append(commandset);
  document.getElementById("mainKeyset").after(keyset);
})();
