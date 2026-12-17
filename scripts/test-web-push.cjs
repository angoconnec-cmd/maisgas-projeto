const assert = require('node:assert/strict');
const test = require('node:test');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');
const file = name => fs.readFileSync(path.join(__dirname, '../MaisGas_Projeto_Atualizado/web', name), 'utf8');
function browser(config, { reply = 'denied', secure = true } = {}) {
  let requests = 0;
  const env = { maisGasPushConfig: config, isSecureContext: secure,
    Notification: { permission: 'default', requestPermission: async () => { requests++; return reply; } },
    navigator: { serviceWorker: {} }, PushManager: {} };
  env.window = env;
  vm.runInNewContext(file('gas-web-push.js'), env);
  return { api: env.maisGasPush, requests: () => requests };
}
test('nothing loads or asks on an unconfigured or insecure site', async () => {
  for (const subject of [browser(null), browser({}, {secure:false})]) {
    assert.equal(subject.api.supported, false);
    assert.equal(await subject.api.token(true), 'unsupported');
    assert.equal(subject.requests(), 0);
  }
});
test('permission is requested on a tap only; a denial skips registration', async () => {
  const subject = browser({});
  assert.equal(await subject.api.token(false), 'default');
  assert.equal(subject.requests(), 0);
  assert.equal(await subject.api.token(true), 'denied');
  assert.equal(subject.requests(), 1);
});
test('a notification tap focuses the site and never opens an external target', async () => {
  let listener, done, focused = 0;
  const self = { maisGasPushConfig: {firebase:{}}, location: { origin: 'https://example.test' },
    addEventListener: (event, f) => { assert.equal(event, 'notificationclick'); listener = f; },
    clients: { matchAll: async () => [{url:'https://other.test/'}, {
      url:'https://example.test/pedidos', focus: async () => { focused++; }
    }], openWindow: async () => { assert.fail('existing +Gas tab should be focused'); } } };
  vm.runInNewContext(file('firebase-messaging-sw.js'), { self, URL,
    importScripts() {}, firebase: { initializeApp() {}, messaging() {} } });
  listener({ stopImmediatePropagation() {}, notification: { close() {} }, waitUntil: p => { done = p; } });
  await done;
  assert.equal(focused, 1);
});
