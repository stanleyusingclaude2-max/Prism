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

async function page(online = true, lang = 'zh-Hans') {
  const ui = {}, document = new Element(), requests = [], timers = {};
  const phone = { saved: new Map(), online, now: 0, expiresAt: 3600, freeBytes: 1e9, asked: [] };
  document.body = new Element();
  document.documentElement = { lang };
  document.getElementById = id => ui[id] ??= new Element();
  document.createElement = () => new Element();
  class Upload extends EventTarget {
    constructor() { super(); this.upload = new Element(); }
    open(_, url) { this.query = Object.fromEntries(new URL(url, 'http://phone.test').searchParams); }
    setRequestHeader(key, value) { if (key === 'X-Prism-Upload-ID') this.id = value; }
    send(file) { this.file = file; requests.push(this); }
    async fail() { this.dispatchEvent(new Event('error')); await settle(); }
    async finish(code = 201, data = {}) {
      this.status = code; this.responseText = JSON.stringify(data);
      this.dispatchEvent(new Event('load')); await settle();
    }
  }
  vm.runInNewContext(script, {
    crypto: require('node:crypto').webcrypto, document, window: new Element(), location: {host: 'phone.test', pathname: '/sample/'},
    setInterval: (fn, delay) => { timers[delay] = fn; }, setTimeout, clearTimeout, AbortController,
    Date: {now: () => phone.now}, XMLHttpRequest: Upload,
    fetch: async (_, options) => {
      const size = options.headers['X-Prism-File-Size'], target = options.headers['X-Prism-Upload-Target'];
      if (size) phone.asked.push(Number(size));
      if (phone.hold) await phone.hold;
      if (!phone.online) throw new Error('Offline');
      return { ok: true, status: 200, json: async () => ({
        filename: phone.saved.get(options.headers['X-Prism-Upload-ID']), freeBytes: phone.freeBytes,
        ...(size && {fits: Number(size) <= phone.freeBytes}),
        ...(phone.refuses && target?.includes(encodeURIComponent(phone.refuses)) && {refusal: 'Not this name.'}), expiresAt: phone.expiresAt, serverTime: phone.now / 1000}) };
    }
  });
  await settle();
  return {ui, phone, requests, timers,
    async enqueue(count, size = 4) {
      ui.picker.files = Array.from({length: count}, (_, n) => ({name: n + '.mp4', size}));
      ui.picker.dispatchEvent(new Event('change'));
      await settle();
    },
    states: () => ui.queue.children.map(row => row.className.split(' ')[1]),
    names: () => (ui.queue?.children ?? []).map(row => row.children[0].children[0].children[0].textContent),
    // Lets go of files and folders somewhere on the page.
    async drop(...entries) {
      const items = entries.map(entry => ({kind: 'file', webkitGetAsEntry: () => entry}));
      // A browser lists a folder among the files too, as one without contents.
      const files = entries.map(entry => entry.isFile ? entry.content : {name: entry.name, size: 0});
      document.dispatchEvent(Object.assign(new Event('drop'), {dataTransfer: {items, files, types: ['Files']}}));
      await settle(); await settle();
    }
  };
}

// What `webkitGetAsEntry` gives for a file, and for a folder, whose contents
// come in pieces as in the browsers.
const file = (name, size = 4) => ({name, isFile: true, isDirectory: false, content: {name, size}, file(done) { done(this.content); }});
const folder = (name, ...entries) => ({name, isFile: false, isDirectory: true, createReader: () => ({
  readEntries(done, failed) {
    if (entries[0] === 'locked') { failed(new Error('Not allowed')); return; }
    done(entries.splice(0, 2));
  }
})});

test('first network error holds seven further files until explicit, successful reconnect', async () => {
  const p = await page();
  await p.enqueue(8);
  await p.requests[0].fail();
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
  for (let i = 1; i <= 8; i++) await p.requests[i].finish();
  assert.deepEqual(p.states(), Array(8).fill('completed'));
  assert.equal(p.requests.length, 9);
});

test('offline page holds the entire queue', async () => {
  const p = await page(false);
  await p.enqueue(8);
  assert.equal(p.requests.length, 0);
  assert.equal(p.ui.reconnect.hidden, false);
});

test('single file errors allow the queue to advance, retry only failed files', async () => {
  const p = await page();
  await p.enqueue(3);
  await p.requests[0].finish(415);
  await p.requests[1].finish();
  await p.requests[2].finish(500);
  await settle();
  assert.deepEqual(p.states(), ['failed','completed','failed']);
  p.ui.retryAll.click();
  await settle();
  await p.requests[3].finish();
  await p.requests[4].finish();
  assert.deepEqual(p.requests.map(x => x.file.name), ['0.mp4','1.mp4','2.mp4','0.mp4','2.mp4']);
  assert.deepEqual(p.states(), Array(3).fill('completed'));
});

test('expiry drains the active file and prevents all further starts', async () => {
  const p = await page();
  await p.enqueue(3);
  p.phone.now = 3600001;
  p.timers[1000]();
  await p.requests[0].finish();
  assert.equal(p.ui.reconnect.hidden, true);
  assert.equal(p.ui.picker.disabled, true);
  assert.equal(p.requests.length, 1);
  assert.deepEqual(p.states(), ['completed','waiting','waiting']);
});

test('server rejection of expired address ends retries', async () => {
  const p = await page();
  await p.enqueue(2);
  await p.requests[0].finish(403);
  assert.equal(p.ui.reconnect.hidden, true);
  assert.equal(p.requests.length, 1);
  assert.equal(p.ui.picker.disabled, true);
});

test('lost acknowledgement recovers the saved name without resending the file', async () => {
  const p = await page();
  await p.enqueue(2);
  const id = p.requests[0].id;
  assert.match(id, /^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/);
  p.phone.saved.set(id, '0 (1).mp4');
  await p.requests[0].fail();
  p.ui.reconnect.click();
  await settle();
  assert.deepEqual(p.states(), ['completed', 'uploading']);
  assert.equal(p.requests[1].file.name, '1.mp4');
  assert.match(p.ui.queue.children[0].children[0].children[0].children[1].textContent, /0 \(1\).mp4/);
  await p.requests[1].finish();
  await p.enqueue(1);
  assert.notEqual(id, p.requests[2].id);
});

for (const code of [429, 507]) {
  test('server ' + code + ' pauses without claiming a disconnect', async () => {
    const p = await page();
    await p.enqueue(2);
    await p.requests[0].finish(code, {message: 'Please wait'});
    assert.equal(p.ui.connectionLabel.textContent, labels.connected);
    assert.equal(p.ui.reconnect.textContent, labels.retry);
    assert.equal(p.ui.banner.textContent, 'Please wait');
    assert.deepEqual(p.states(), ['paused', 'waiting']);
    p.ui.reconnect.click();
    await settle();
    assert.equal(p.requests[0].id, p.requests[1].id);
    await p.requests[1].finish();
    await p.requests[2].finish();
    assert.deepEqual(p.states(), ['completed', 'completed']);
  });
}

test('a file larger than the free space is held back with the reason, not sent', async () => {
  const p = await page();
  await p.enqueue(1, 2e9);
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
  await p.requests[0].finish();
  assert.deepEqual(p.states(), ['completed']);
});

test('the phone is asked about every file, just before it is sent', async () => {
  const p = await page();
  await p.enqueue(3, 4e8);
  assert.deepEqual(p.phone.asked, [4e8]);
  p.phone.freeBytes = 6e8;
  await p.requests[0].finish();
  assert.equal(p.requests.length, 2);
  p.phone.freeBytes = 2e8;
  await p.requests[1].finish();
  assert.equal(p.requests.length, 2);
  assert.deepEqual(p.phone.asked, [4e8, 4e8, 4e8]);
  assert.deepEqual(p.states(), ['completed', 'completed', 'paused']);
  assert.equal(p.ui.banner.textContent, labels.noSpace);
  assert.equal(p.ui.capacity.textContent, '200 MB');
  p.phone.freeBytes = 1e9;
  p.ui.reconnect.click();
  await settle();
  await p.requests[2].finish();
  assert.deepEqual(p.states(), Array(3).fill('completed'));
});

test('a name the phone cannot use is refused before the file is sent, and the files behind it go on', async () => {
  const p = await page();
  p.phone.refuses = 'a\\b';
  await p.drop(folder('a\\b', file('1.mp4')), folder('c d', file('2 & 3.mp4')));
  assert.deepEqual(p.names(), ['a\\b/1.mp4', 'c d/2 & 3.mp4']);
  assert.deepEqual(p.requests.map(upload => upload.query), [{name: '2 & 3.mp4', folder: 'c d'}]);
  assert.deepEqual(p.states(), ['failed', 'uploading']);
  assert.equal(p.ui.queue.children[0].children[0].children[0].children[1].textContent, 'Not this name.');
  await p.requests[0].finish();
  assert.deepEqual(p.states(), ['failed', 'completed']);
  assert.equal(p.ui.banner.textContent, '');
  // It is asked again, not sent.
  p.ui.retryAll.click();
  await settle();
  assert.equal(p.requests.length, 1);
  assert.deepEqual(p.states(), ['failed', 'completed']);
});

test('a file cancelled while the phone is asked is not sent, the next one is', async () => {
  const p = await page();
  let answer;
  p.phone.hold = new Promise(resolve => { answer = resolve; });
  await p.enqueue(2);
  assert.deepEqual(p.states(), ['waiting', 'waiting']);
  const cancel = p.ui.queue.children[0].children[0].children[2].children[1];
  cancel.click();
  assert.deepEqual(p.states(), ['cancelled', 'waiting']);
  p.phone.hold = null; answer();
  await settle();
  assert.deepEqual(p.requests.map(x => x.file.name), ['1.mp4']);
  assert.deepEqual(p.states(), ['cancelled', 'uploading']);
});

test('a phone that does not answer pauses the queue before anything is sent', async () => {
  const p = await page();
  p.phone.online = false;
  await p.enqueue(2);
  assert.equal(p.requests.length, 0);
  assert.deepEqual(p.states(), ['waiting', 'waiting']);
  assert.equal(p.ui.banner.textContent, labels.unreachable);
  assert.equal(p.ui.reconnect.hidden, false);
  p.phone.online = true;
  p.ui.reconnect.click();
  await settle();
  assert.equal(p.requests.length, 1);
});

test('a session that ends while the phone is asked sends nothing more', async () => {
  const p = await page();
  let answer;
  p.phone.hold = new Promise(resolve => { answer = resolve; });
  await p.enqueue(1);
  p.phone.now = 3600001;
  p.timers[1000]();
  p.phone.hold = null; answer();
  await settle();
  assert.equal(p.requests.length, 0);
  assert.deepEqual(p.states(), ['waiting']);
  assert.equal(p.ui.banner.textContent, labels.expired);
});

test('an answer from before a pause is not used after reconnecting', async () => {
  const p = await page();
  let refuse;
  p.phone.hold = new Promise((_, reject) => { refuse = reject; });
  await p.enqueue(1);
  // The phone drops out, then comes back while the first question is still open.
  p.phone.hold = null; p.phone.online = false;
  p.timers[10000]();
  await settle();
  assert.equal(p.ui.banner.textContent, labels.unreachable);
  p.phone.online = true;
  p.ui.reconnect.click();
  await settle();
  assert.equal(p.requests.length, 0);
  refuse(new Error('Timed out'));
  await settle();
  assert.equal(p.ui.banner.textContent, '');
  assert.deepEqual(p.states(), ['uploading']);
});

test('cancelling the file that does not fit lets the others go on', async () => {
  const p = await page();
  p.phone.freeBytes = 5e8;
  p.ui.picker.files = [{name: 'long.mp4', size: 6e8}, {name: 'short.mp4', size: 4}];
  p.ui.picker.dispatchEvent(new Event('change'));
  await settle();
  assert.deepEqual(p.states(), ['paused', 'waiting']);
  p.ui.queue.children[0].children[0].children[2].children[1].click();
  await settle();
  assert.deepEqual(p.requests.map(x => x.file.name), ['short.mp4']);
  assert.deepEqual(p.states(), ['cancelled', 'uploading']);
  assert.equal(p.ui.banner.textContent, '');
  assert.equal(p.ui.reconnect.hidden, true);
});

test('cancelling a file after a lost connection does not reconnect by itself', async () => {
  const p = await page();
  await p.enqueue(2);
  await p.requests[0].fail();
  p.ui.queue.children[0].children[0].children[2].children[1].click();
  await settle();
  assert.equal(p.requests.length, 1);
  assert.deepEqual(p.states(), ['cancelled', 'waiting']);
  assert.equal(p.ui.reconnect.hidden, false);
});

test('sizes read as on the phone, in the language of the page', async () => {
  const written = { 'zh-Hans': ['30.73 GB', '12.0 MB / 24.5 MB'], de: ['30,73 GB', '12,0 MB / 24,5 MB'],
                    'pt-BR': ['30,73 GB', '12,0 MB / 24,5 MB'], ar: ['30.73 GB', '12.0 MB / 24.5 MB'] };
  for (const [lang, [free, sent]] of Object.entries(written)) {
    const p = await page(true, lang);
    p.phone.freeBytes = 30_730_000_000;
    await p.enqueue(1, 24_500_000);
    assert.equal(p.ui.capacity.textContent, free);
    const progress = new Event('progress');
    Object.assign(progress, { lengthComputable: true, loaded: 12_000_000 });
    p.requests[0].upload.dispatchEvent(progress);
    const meta = p.ui.queue.children[0].children[0].children[0].children[1];
    assert.equal(meta.textContent, sent + ' · 48%');
  }
});

test('a dropped folder arrives with its folders, in order, without what is no video or picture', async () => {
  const p = await page();
  await p.drop(folder('旅行',
    folder('第 10 天', file('b.jpg')), folder('第 2 天', file('IMG_10.MOV'), file('IMG_9.MOV'), file('.DS_Store'), file('notes.txt')),
    file('封面.png'), file('Thumbs.db'), file('字幕.srt'), folder('.hidden', file('c.mp4')), folder('空')));
  assert.deepEqual(p.names(), ['旅行/封面.png', '旅行/第 2 天/IMG_9.MOV', '旅行/第 2 天/IMG_10.MOV', '旅行/第 10 天/b.jpg']);
  assert.equal(p.ui.notice.hidden, false);
  assert.equal(p.ui.notice.textContent, labels.skipped.replace('{0}', '2'));
  for (let i = 0; i < 4; i++) await p.requests[i].finish(201, {filename: p.names()[i]});
  assert.deepEqual(p.requests.map(x => x.query), [
    {name: '封面.png', folder: '旅行'}, {name: 'IMG_9.MOV', folder: '旅行/第 2 天'},
    {name: 'IMG_10.MOV', folder: '旅行/第 2 天'}, {name: 'b.jpg', folder: '旅行/第 10 天'}]);
  assert.deepEqual(p.states(), Array(4).fill('completed'));
});

test('files beside a dropped folder go to the top of the library, and say what is wrong with them', async () => {
  const p = await page();
  await p.drop(file('a.mp4'), folder('夹', file('b.mp4')), file('c.txt'));
  assert.deepEqual(p.names(), ['a.mp4', 'c.txt', '夹/b.mp4']);
  assert.deepEqual(p.states(), ['uploading', 'failed', 'waiting']);
  assert.deepEqual(p.requests[0].query, {name: 'a.mp4'});
  assert.equal(p.ui.notice.hidden, true);
});

test('files dropped anywhere on the page are taken, and nothing but files', async () => {
  const p = await page();
  await p.drop(file('a.mp4'), file('b.png'));
  assert.deepEqual(p.names(), ['a.mp4', 'b.png']);
  await p.drop();
  assert.equal(p.names().length, 2);
});

test('a folder with nothing to send says so, until something else is chosen', async () => {
  const p = await page();
  await p.drop(folder('文档', file('a.pdf'), folder('System Volume Information', 'locked')));
  assert.equal(p.names().length, 0);
  assert.equal(p.ui.notice.textContent, labels.nothingInFolder);
  assert.equal(p.ui.notice.hidden, false);
  await p.enqueue(1);
  assert.equal(p.ui.notice.hidden, true);
});

test('a chosen folder is sent like a dropped one', async () => {
  const p = await page();
  p.ui.folderPicker.files = ['夹/b.mp4', '夹/.DS_Store', '夹/内/a.jpg', '夹/.隐藏/c.jpg', '夹/说明.txt']
    .map(path => ({name: path.split('/').pop(), size: 4, webkitRelativePath: path}));
  p.ui.folderPicker.dispatchEvent(new Event('change'));
  await settle();
  assert.deepEqual(p.names(), ['夹/b.mp4', '夹/内/a.jpg']);
  assert.deepEqual(p.requests[0].query, {name: 'b.mp4', folder: '夹'});
  assert.equal(p.ui.notice.textContent, labels.skipped.replace('{0}', '1'));
});

test('an expired page takes no folder', async () => {
  const p = await page();
  p.phone.now = 3600001;
  p.timers[1000]();
  await p.drop(folder('夹', file('b.mp4')));
  assert.equal(p.names().length, 0);
  assert.equal(p.ui.chooseFolder.disabled, true);
});
