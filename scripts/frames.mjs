// Saves the parts that the pictures of the README are made of. Called by scripts/pictures.py with a folder.
import { writeFile, mkdir } from 'node:fs/promises';
import { openChrome, pause } from './chrome.mjs';

const folder = process.argv[2], wanted = new Set(process.argv.slice(3)), chrome = await openChrome();

async function open(query, width, height, scale = 2) {
  const page = await chrome.page(`scripts/pictures.html?${new URLSearchParams({ width, height, ...query })}`, { width, height, scale });
  while (!await page.run('window.isReady === true')) await pause(50);
  await page.call('Emulation.setDefaultBackgroundColorOverride', { color: { r: 0, g: 0, b: 0, a: 0 } });
  return page;
}
async function film(name, query, width, height, seconds, rate) {
  const page = await open(query, width, height);
  await mkdir(`${folder}/${name}`, { recursive: true });
  for (let i = 0; i < seconds * rate; i++) {
    await page.run(`show(${i / rate}, ${seconds})`);
    await writeFile(`${folder}/${name}/${String(i).padStart(3, '0')}.png`, await page.shot());
  }
}
async function picture(name, query, width, height, scale) { await writeFile(`${folder}/${name}.png`, await (await open(query, width, height, scale)).shot()); }

const jobs = {
  banner: () => film('banner', { what: 'banner', sky: 0.1 }, 880, 440, 10, 12),
  'banner-dark': () => film('banner-dark', { what: 'banner', sky: 0.93 }, 880, 440, 10, 12),
  download: () => picture('download', { what: 'button', text: 'Download for Mac' }, 256, 70, 3),
  play: () => picture('play', { what: 'button', text: 'Try it on the page', kind: 'second' }, 256, 70, 3),
  card: () => picture('card', { what: 'card', dot: 5, sky: 0.25, floor: 0.07 }, 1200, 630, 1),
  land: () => picture('land', { what: 'land', dot: 2.5, sky: 0.2, floor: 0.09 }, 720, 400, 2),
  dmg: () => picture('dmg', { what: 'land', dot: 3, sky: 0.02, floor: 0.12 }, 600, 400, 2),
};
try { await Promise.all(Object.entries(jobs).filter(([name]) => !wanted.size || wanted.has(name)).map(([, job]) => job())); } finally { await chrome.close(); }
