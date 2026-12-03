// Run: node --test   (stubs electron, so no Electron install is needed)
const assert = require('node:assert');
const test = require('node:test');
const Module = require('node:module');

function loadMain(gotLock) {
  const calls = { whenReady: 0, quit: 0 };
  const app = {
    setName() {},
    on() {},
    requestSingleInstanceLock: () => gotLock,
    quit: () => { calls.quit += 1; },
    whenReady: () => { calls.whenReady += 1; return new Promise(() => {}); },
  };
  const load = Module._load;
  Module._load = function (request, ...rest) {
    return request === 'electron' ? { app } : load.call(this, request, ...rest);
  };
  const file = require.resolve('../src/main.js');
  delete require.cache[file];
  try {
    return { main: require(file), calls };
  } finally {
    Module._load = load;
  }
}

test('a second instance quits without starting the app', () => {
  assert.deepStrictEqual(loadMain(false).calls, { whenReady: 0, quit: 1 });
  assert.deepStrictEqual(loadMain(true).calls, { whenReady: 1, quit: 0 });
});

test('isNetflix compares the host, not a substring', () => {
  const { isNetflix } = loadMain(true).main;
  for (const url of ['https://www.netflix.com/browse', 'https://netflix.com/', 'https://help.netflix.com/node/1']) {
    assert.ok(isNetflix(url), url);
  }
  for (const url of ['https://netflix.com.evil.example/', 'https://evil.example/?next=netflix.com',
    'https://notnetflix.com/', 'http://www.netflix.com/', 'not a url']) {
    assert.ok(!isNetflix(url), url);
  }
});
