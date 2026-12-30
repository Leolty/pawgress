// Opens pages of this repository in a hidden Google Chrome, to look at them and to make pictures. Needs Node 22.
import { spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { extname, join, normalize } from 'node:path';

const root = new URL('..', import.meta.url).pathname;
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.webp': 'image/webp', '.png': 'image/png', '.woff2': 'font/woff2' };

export async function openChrome() {
  const server = createServer(async (request, response) => {
    try {
      const path = normalize(decodeURIComponent(new URL(request.url, 'http://x').pathname)).replace(/\/$/, '/index.html');
      const body = await readFile(join(root, path));
      response.writeHead(200, { 'content-type': TYPES[extname(path)] ?? 'application/octet-stream' }).end(body);
    } catch { response.writeHead(404).end(); }
  });
  await new Promise(done => server.listen(0, '127.0.0.1', done));
  const profile = await mkdtemp(join(tmpdir(), 'pawgress-'));
  const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--no-first-run', '--hide-scrollbars', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows', '--force-color-profile=srgb', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  const address = await new Promise((done, fail) => { let text = ''; chrome.stderr.on('data', data => { text += data; const found = text.match(/ws:\/\/\S+/); if (found) done(found[0]); }); chrome.on('exit', () => fail(new Error('Chrome did not start'))); });
  const socket = new WebSocket(address), waiting = new Map(), listeners = [];
  await new Promise(done => { socket.onopen = done; });
  let id = 0;
  socket.onmessage = ({ data }) => { const m = JSON.parse(data); if (m.id) { const { done, fail } = waiting.get(m.id); waiting.delete(m.id); m.error ? fail(new Error(m.error.message)) : done(m.result); } else listeners.forEach(listener => listener(m)); };
  const send = (method, params = {}, sessionId) => new Promise((done, fail) => { waiting.set(++id, { done, fail }); socket.send(JSON.stringify({ id, method, params, sessionId })); });

  return {
    async page(path, { width, height, scale = 2, dark = false, still = false, mobile = false } = {}) {
      const { targetId } = await send('Target.createTarget', { url: 'about:blank' }), { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
      const call = (method, params) => send(method, params, sessionId), problems = [];
      listeners.push(m => { if (m.sessionId !== sessionId) return; if (m.method === 'Runtime.exceptionThrown') problems.push(m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text); if (m.method === 'Log.entryAdded' && m.params.entry.level === 'error') problems.push(`${m.params.entry.text} ${m.params.entry.url ?? ''}`); });
      await Promise.all([call('Page.enable'), call('Runtime.enable'), call('Log.enable')]);
      await call('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: scale, mobile });
      await call('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: dark ? 'dark' : 'light' }, { name: 'prefers-reduced-motion', value: still ? 'reduce' : 'no-preference' }] });
      await call('Emulation.setFocusEmulationEnabled', { enabled: true });
      const loaded = new Promise(done => listeners.push(m => { if (m.sessionId === sessionId && m.method === 'Page.loadEventFired') done(); }));
      await call('Page.navigate', { url: `http://127.0.0.1:${server.address().port}/${path}` });
      await loaded;
      return {
        problems, call,
        async run(code) { const { result, exceptionDetails } = await call('Runtime.evaluate', { expression: code, awaitPromise: true, returnByValue: true }); if (exceptionDetails) throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text); return result.value; },
        async shot(clip) { const { data } = await call('Page.captureScreenshot', { format: 'png', ...(clip && { clip: { scale: 1, ...clip } }) }); return Buffer.from(data, 'base64'); },
      };
    },
    async close() { socket.close(); chrome.removeAllListeners('exit'); const over = new Promise(done => chrome.once('exit', done)); chrome.kill(); await over; server.close(); server.closeAllConnections(); await rm(profile, { recursive: true, force: true, maxRetries: 5 }); },
  };
}
export const pause = ms => new Promise(done => setTimeout(done, ms));
