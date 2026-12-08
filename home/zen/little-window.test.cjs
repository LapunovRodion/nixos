const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const { pathToFileURL } = require('node:url');

function setup(args) {
  const opened = [];
  let factory;
  let category;
  const context = {
    Components: {
      ID: value => value,
      manager: { QueryInterface: () => ({ registerFactory: (_id, _name, _contract, value) => { factory = value; } }) },
      interfaces: { nsIComponentRegistrar: 'registrar', nsICommandLineHandler: 'handler' },
    },
    ChromeUtils: {
      generateQI: () => function () { return this; },
      importESModule: spec => {
        assert.equal(spec, 'resource:///modules/zen/littlewindow/ZenLittleWindow.sys.mjs');
        return { ZenLittleWindow: { open: options => opened.push(options) } };
      },
    },
    Services: { catMan: { addCategoryEntry: (...entry) => { category = entry; } } },
  };
  vm.runInNewContext(fs.readFileSync(path.join(__dirname, 'little-window.js'), 'utf8'), context);
  assert.equal(category[0], 'command-line-handler');
  assert.ok(category[1] < 'm-browser');
  const commandLine = {
    preventDefault: false,
    get length() { return args.length; },
    findFlag: flag => args.indexOf(`--${flag}`),
    getArgument: index => args[index],
    removeArguments: (start, end) => args.splice(start, end - start + 1),
    resolveURI: value => {
      const uri = value.startsWith('/') ? pathToFileURL(value) : new URL(value);
      return { scheme: uri.protocol.slice(0, -1), spec: uri.href };
    },
  };
  return { handler: factory.createInstance('handler'), commandLine, opened };
}

test('external links are consumed before Firefox fallback and open directly in Little Zen', () => {
  const { handler, commandLine, opened } = setup(['--little-window', 'https://example.com/a?x=1&y=2']);
  handler.handle(commandLine);
  assert.equal(commandLine.preventDefault, true);
  assert.equal(commandLine.length, 0);
  assert.equal(opened.length, 1);
  assert.equal(opened[0].url, 'https://example.com/a?x=1&y=2');
  assert.equal(opened[0].fromAnotherApplication, true);
});

test('multiple links and local HTML files do not leak to the normal browser handler', () => {
  const { handler, commandLine, opened } = setup(['--little-window', 'http://example.com', '/tmp/page with spaces.html']);
  handler.handle(commandLine);
  assert.equal(commandLine.length, 0);
  assert.equal(opened.length, 2);
  assert.equal(opened[1].url, 'file:///tmp/page%20with%20spaces.html');
});

test('ordinary browser launches and desktop launches without a URL keep native behavior', () => {
  for (const args of [[], ['--little-window'], ['--new-window', 'https://example.com']]) {
    const { handler, commandLine, opened } = setup(args);
    handler.handle(commandLine);
    assert.equal(commandLine.preventDefault, false);
    assert.equal(opened.length, 0);
  }
});

test('invalid and privileged URLs are rejected without normal browser fallback', () => {
  for (const url of ['javascript:alert(1)', 'data:text/html,test', 'chrome://browser/content/browser.xhtml', 'not a URL']) {
    const { handler, commandLine, opened } = setup(['--little-window', url]);
    assert.throws(() => handler.handle(commandLine));
    assert.equal(commandLine.preventDefault, true);
    assert.equal(commandLine.length, 0);
    assert.equal(opened.length, 0);
  }
});
