// Run the actual upload queue offline with Node 18+. No phone or network required.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const test = require('node:test');
const source = fs.readFileSync(path.join(__dirname, '../Playit/Transfer/UploadPage.swift'), 'utf8');
const labels = Object.fromEntries([...source.matchAll(/\("(\w+)", "([^"]+)"\)/g)].map(m => [m[1], m[2]]));
// Mirror the Swift template's conversion of format arguments for the JS queue.
for (const key in labels) {
  let index = 0;
  labels[key] = labels[key].replace(/%(?:@|lld)/g, () => '{' + index++ + '}');
}
const script = source.split('<script>').pop().split('</script>')[0].replace('{{scriptTexts}}', JSON.stringify(labels));
const settle = () => new Promise(resolve => setImmediate(resolve));

class Element extends EventTarget {
  constructor() {
    super();
    this.children = [];
    this.classList = { add() {}, remove() {}, toggle() {} };
  }
  append(...items) { this.children.push(...items); }
  appendChild(child) { this.append(child); }
  setAttribute() {}
  click() { if (!this.disabled) this.dispatchEvent(new Event('click')); }
}

async function page(online = true) {
  const ui = {}, document = new Element(), requests = [], timers = {};
  const phone = { saved: new Map(), online, now: 0, expiresAt: 3600, freeBytes: 1e9 };
  document.body = new Element();
  document.getElementById = id => ui[id] ??= new Element();
  document.createElement = () => new Element();
  class Upload extends EventTarget {
    constructor() { super(); this.upload = new Element(); }
    open() {}
    setRequestHeader(key, value) { if (key === 'X-Prism-Upload-ID') this.id = value; }
    send(file) { this.file = file; requests.push(this); }
    fail() { this.dispatchEvent(new Event('error')); }
    finish(code = 201, data = {}) { this.status = code; this.responseText = JSON.stringify(data); this.dispatchEvent(new Event('load')); }
  }
  vm.runInNewContext(script, {
    crypto: require('node:crypto').webcrypto, document, window: new Element(), location: {host: 'phone.test', pathname: '/sample/'},
    setInterval: (fn, delay) => { timers[delay] = fn; }, setTimeout, clearTimeout, AbortController,
    Date: {now: () => phone.now}, XMLHttpRequest: Upload,
    fetch: async (_, options) => {
      if (!phone.online) throw new Error('Offline');
      return { ok: true, status: 200, json: async () => ({filename: phone.saved.get(options.headers['X-Prism-Upload-ID']), freeBytes: phone.freeBytes, expiresAt: phone.expiresAt, serverTime: phone.now / 1000}) };
    }
  });
  await settle();
  return {ui, phone, requests, timers,
    enqueue(count, size = 4) {
      ui.picker.files = Array.from({length: count}, (_, n) => ({name: n + '.mp4', size}));
      ui.picker.dispatchEvent(new Event('change'));
    },
    states: () => ui.queue.children.map(row => row.className.split(' ')[1])
  };
}

test('first network error holds seven further files until explicit, successful reconnect', async () => {
  const p = await page();
  p.enqueue(8);
  p.requests[0].fail();
  assert.equal(p.requests.length, 1);
  assert.deepEqual(p.states(), ['paused', ...Array(7).fill('waiting')]);
  p.phone.online = false;
  p.ui.reconnect.click();
  await settle();
  assert.equal(p.requests.length, 1);
  p.phone.online = true;
  p.ui.reconnect.click();
  await settle();
  assert.equal(p.requests[1].file, p.requests[0].file);
  assert.equal(p.requests[1].id, p.requests[0].id);
  for (let i = 1; i <= 8; i++) p.requests[i].finish();
  assert.deepEqual(p.states(), Array(8).fill('completed'));
  assert.equal(p.requests.length, 9);
});

test('offline page holds the entire queue', async () => {
  const p = await page(false);
  p.enqueue(8);
  assert.equal(p.requests.length, 0);
  assert.equal(p.ui.reconnect.hidden, false);
});

test('single file errors allow the queue to advance, retry only failed files', async () => {
  const p = await page();
  p.enqueue(3);
  p.requests[0].finish(415);
  p.requests[1].finish();
  p.requests[2].finish(500);
  await settle();
  assert.deepEqual(p.states(), ['failed','completed','failed']);
  p.ui.retryAll.click();
  p.requests[3].finish();
  p.requests[4].finish();
  assert.deepEqual(p.requests.map(x => x.file.name), ['0.mp4','1.mp4','2.mp4','0.mp4','2.mp4']);
  assert.deepEqual(p.states(), Array(3).fill('completed'));
});

test('expiry drains the active file and prevents all further starts', async () => {
  const p = await page();
  p.enqueue(3);
  p.phone.now = 3600001;
  p.timers[1000]();
  p.requests[0].finish();
  assert.equal(p.ui.reconnect.hidden, true);
  assert.equal(p.ui.picker.disabled, true);
  assert.equal(p.requests.length, 1);
  assert.deepEqual(p.states(), ['completed','waiting','waiting']);
});

test('server rejection of expired address ends retries', async () => {
  const p = await page();
  p.enqueue(2);
  p.requests[0].finish(403);
  assert.equal(p.ui.reconnect.hidden, true);
  assert.equal(p.requests.length, 1);
  assert.equal(p.ui.picker.disabled, true);
});

test('lost acknowledgement recovers the saved name without resending the file', async () => {
  const p = await page();
  p.enqueue(2);
  const id = p.requests[0].id;
  assert.match(id, /^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/);
  p.phone.saved.set(id, '0 (1).mp4');
  p.requests[0].fail();
  p.ui.reconnect.click();
  await settle();
  assert.deepEqual(p.states(), ['completed', 'uploading']);
  assert.equal(p.requests[1].file.name, '1.mp4');
  assert.match(p.ui.queue.children[0].children[0].children[0].children[1].textContent, /0 \(1\).mp4/);
  p.requests[1].finish();
  p.enqueue(1);
  assert.notEqual(id, p.requests[2].id);
});

for (const code of [429, 507]) {
  test('server ' + code + ' pauses without claiming a disconnect', async () => {
    const p = await page();
    p.enqueue(2);
    p.requests[0].finish(code, {message: 'Please wait'});
    assert.equal(p.ui.connectionLabel.textContent, labels.connected);
    assert.equal(p.ui.reconnect.textContent, labels.retry);
    assert.equal(p.ui.banner.textContent, 'Please wait');
    assert.deepEqual(p.states(), ['paused', 'waiting']);
    p.ui.reconnect.click();
    await settle();
    assert.equal(p.requests[0].id, p.requests[1].id);
    p.requests[1].finish();
    p.requests[2].finish();
    assert.deepEqual(p.states(), ['completed', 'completed']);
  });
}

test('a file larger than the free space is held back with the reason, not sent', async () => {
  const p = await page();
  p.enqueue(1, 2e9);
  assert.equal(p.requests.length, 0);
  assert.deepEqual(p.states(), ['paused']);
  assert.equal(p.ui.banner.textContent, labels.noSpace);
  assert.equal(p.ui.connectionLabel.textContent, labels.connected);
  assert.equal(p.ui.reconnect.textContent, labels.retry);
  p.ui.reconnect.click();
  await settle();
  assert.equal(p.requests.length, 0);
  // Space was made on the phone.
  p.phone.freeBytes = 3e9;
  p.ui.reconnect.click();
  await settle();
  assert.equal(p.requests.length, 1);
  p.requests[0].finish();
  assert.deepEqual(p.states(), ['completed']);
});

test('a batch is sent as far as the space reaches, asking again when it gets tight', async () => {
  const p = await page();
  p.enqueue(3, 4e8);
  p.phone.freeBytes = 6e8;
  p.requests[0].finish();
  assert.equal(p.requests.length, 2);
  p.phone.freeBytes = 2e8;
  p.requests[1].finish();
  // What was sent since the last answer might have filled the phone.
  assert.equal(p.requests.length, 2);
  await settle();
  assert.deepEqual(p.states(), ['completed', 'completed', 'paused']);
  assert.equal(p.ui.banner.textContent, labels.noSpace);
  p.phone.freeBytes = 1e9;
  p.ui.reconnect.click();
  await settle();
  p.requests[2].finish();
  assert.deepEqual(p.states(), Array(3).fill('completed'));
});
