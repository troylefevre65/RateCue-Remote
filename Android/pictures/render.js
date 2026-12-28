// SPDX-License-Identifier: GPL-3.0-only
//
// Draws the pictures of this folder with this computer's own browser, which stays out of sight and
// asks the network for nothing. It needs Node 22 or later, and Edge or Chrome. BROWSER names another.
//
//   node render.js covers FOLDER               each cover in covers/ as a picture, for the stand-in
//   node render.js NAME CAPTURES PICTURE.jpg   the picture compose.html has under this name, out of
//                                              the captures in that folder

const { spawn } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { pathToFileURL } = require('url');

const browsers = [
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
  '/usr/bin/google-chrome',
  '/usr/bin/chromium',
];

// What is to be drawn, and where to. A page of compose.html says its size itself.
function drawings([what, from, to]) {
  if (what === 'covers' && from) {
    const covers = path.join(__dirname, 'covers');
    return fs.readdirSync(covers).filter((name) => name.endsWith('.svg')).map((name) => ({
      address: pathToFileURL(path.join(covers, name)).href,
      size: '({ width: 1200, height: 1200 })',
      to: path.join(from, name.replace(/\.svg$/, '.png')),
    }));
  }
  if (what && from && to) {
    const page = pathToFileURL(path.join(__dirname, 'compose.html'));
    page.search = new URLSearchParams({ of: what, from: pathToFileURL(path.resolve(from)).href });
    return [{ address: page.href, size: 'sizeOfPicture()', to }];
  }
  throw new Error('It is node render.js covers FOLDER, or node render.js NAME CAPTURES PICTURE.jpg');
}

// Starts the browser and gives what it is spoken to by.
async function open(browser, profile) {
  const child = spawn(browser, [
    '--headless=new', '--disable-gpu', '--no-first-run', '--no-default-browser-check', '--disable-extensions',
    '--disable-background-networking', '--hide-scrollbars', '--allow-file-access-from-files',
    '--force-color-profile=srgb', '--remote-debugging-port=0', `--user-data-dir=${profile}`, 'about:blank',
  ], { stdio: ['ignore', 'ignore', 'pipe'] });
  const address = await new Promise((found, failed) => {
    let said = '';
    const late = setTimeout(() => failed(new Error(`The browser did not start. ${said}`)), 30000);
    child.on('error', failed);
    child.stderr.on('data', (more) => {
      said += more;
      const at = said.match(/ws:\/\/\S+/);
      if (at) { clearTimeout(late); found(at[0]); }
    });
  });
  const socket = new WebSocket(address);
  await new Promise((opened, failed) => { socket.onopen = opened; socket.onerror = () => failed(new Error('The browser did not answer.')); });
  const asked = new Map();
  const awaited = new Map();
  let last = 0;
  socket.onmessage = (message) => {
    const said = JSON.parse(message.data);
    if (said.id) {
      const { answered, failed } = asked.get(said.id);
      asked.delete(said.id);
      if (said.error) failed(new Error(said.error.message)); else answered(said.result);
    } else if (awaited.has(said.sessionId + said.method)) {
      awaited.get(said.sessionId + said.method)();
    }
  };
  return {
    child,
    ask: (method, params = {}, sessionId) => new Promise((answered, failed) => {
      last += 1;
      asked.set(last, { answered, failed });
      socket.send(JSON.stringify({ id: last, method, params, sessionId }));
    }),
    until: (method, sessionId) => new Promise((happened) => { awaited.set(sessionId + method, happened); }),
  };
}

async function draw({ ask, until }, { address, size, to }) {
  const { targetId } = await ask('Target.createTarget', { url: 'about:blank' });
  const { sessionId } = await ask('Target.attachToTarget', { targetId, flatten: true });
  // What the page gives back, or the reason it could not.
  const run = async (expression) => {
    const { result, exceptionDetails } = await ask('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true }, sessionId);
    if (exceptionDetails) throw new Error(exceptionDetails.exception?.description?.split('\n')[0] ?? exceptionDetails.text);
    return result.value;
  };
  await ask('Page.enable', {}, sessionId);
  const loaded = until('Page.loadEventFired', sessionId);
  await ask('Page.navigate', { url: address }, sessionId);
  await loaded;
  const { width, height } = await run(size);
  await ask('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false }, sessionId);
  await run('Promise.all([...document.images].map((one) => one.decode().catch(() => { throw new Error("There is no " + one.src); })))');
  const { data } = await ask('Page.captureScreenshot', to.endsWith('.jpg') ? { format: 'jpeg', quality: 90 } : { format: 'png' }, sessionId);
  fs.mkdirSync(path.dirname(path.resolve(to)), { recursive: true });
  fs.writeFileSync(to, Buffer.from(data, 'base64'));
  console.log(`${path.basename(to)}, ${width} by ${height}, ${Math.round(fs.statSync(to).size / 1024)} KB`);
  await ask('Target.closeTarget', { targetId });
}

(async () => {
  const all = drawings(process.argv.slice(2));
  const browser = process.env.BROWSER || browsers.find((one) => fs.existsSync(one));
  if (!browser) throw new Error('There is no Edge and no Chrome where one is looked for. BROWSER names a browser of their kind.');
  const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'ratecue-pictures-'));
  let running;
  try {
    running = await open(browser, profile);
    for (const one of all) await draw(running, one);
  } finally {
    if (running) {
      const gone = new Promise((left) => { running.child.on('exit', left); setTimeout(left, 5000); });
      running.ask('Browser.close').catch(() => {});
      await gone;
    }
    try { fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 300 }); } catch { /* The system clears its folder of temporary files. */ }
  }
})().then(() => process.exit(0), (wrong) => { console.error(wrong.message); process.exit(1); });
