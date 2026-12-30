// The creatures, as in the app: ready-made pictures on a sheet, and rules for what an agent's chats look like.

export const AGENTS = ['claude', 'gpt', 'gemini'];
export const NAMES = { claude: 'Claude', gpt: 'Codex', gemini: 'Gemini' };
export const STYLES = { pixel: 'Pixel', flat: 'Flat', glass: 'Jelly Glass', plush: 'Plush', chalk: 'Chalk', neon: 'Neon' };
export const W = 54, H = 62;

// First picture, how many, and seconds. Has to match Sheet.swift.
const CLIPS = { work: [0, 12, 1], jump: [12, 16, 1.4], done: [28, 8, 2.4], rest: [36, 24, 6], sleep: [60, 12, 4], wait: [72, 12, 1], stopped: [84, 12, 2] };
const CLIP_OF = { working: 'work', waiting: 'wait', cheering: 'done', resting: 'rest', asleep: 'sleep', faded: 'sleep', dizzy: 'stopped' };
export const COLORS = { working: '#8fc7ff', waiting: '#ffd45c', cheering: '#80e3b0', resting: '#e6e6e6', asleep: '#b3b3b3', faded: '#8c8c8c', dizzy: '#ff9e80' };

export const clock = { now: () => performance.now() };
export const calm = matchMedia('(prefers-reduced-motion: reduce)');

// MARK: Pictures

const sheets = new Map();
export function sheet(agent, style) {
  const key = `${agent}-${style}`;
  if (!sheets.has(key)) {
    const image = new Image();
    image.src = new URL(`creatures/${key}.webp`, import.meta.url);
    sheets.set(key, { image, isPixel: style === 'pixel', ready: image.decode().then(() => true, () => false) });
  }
  return sheets.get(key);
}

const puppets = new Set();

/** One creature on a canvas. It only paints when its picture changes. */
export class Puppet {
  constructor(canvas, agent, style = 'pixel') {
    Object.assign(this, { canvas, agent, mood: 'resting', start: clock.now() - Math.random() * 4000, jumps: 0, isVisible: true, last: '' });
    this.wear(style);
    puppets.add(this);
    seen.observe(canvas);
    canvas.puppet = this;
  }
  wear(style) {
    const next = sheet(this.agent, style);
    this.wanted = next;
    return next.ready.then(ok => { if (ok && this.wanted === next) { this.sheet = next; this.last = ''; this.fit(); } });
  }
  /** As many pixels as the screen shows. The pixel style always has exactly its own. */
  fit() {
    const box = this.canvas.clientWidth || W, dots = box * devicePixelRatio, n = this.sheet?.isPixel ? 1 : Math.min(4, Math.max(1, Math.ceil(dots / W)));
    if (this.canvas.width !== W * n) { this.canvas.width = W * n; this.canvas.height = H * n; this.last = ''; }
    this.canvas.style.imageRendering = this.sheet?.isPixel && dots >= W ? 'pixelated' : 'auto';
  }
  feel(mood, jumps = false) {
    const now = clock.now();
    if (mood !== this.mood) { this.mood = mood; this.start = now; this.canvas.style.opacity = mood === 'faded' ? 0.5 : 1; }
    if (jumps && !calm.matches) this.jumps = this.start = now;
  }
  paint(now) {
    if (!this.sheet) return;
    const isJumping = this.jumps && now - this.jumps < 1400 && now >= this.jumps;
    const [first, count, seconds] = CLIPS[isJumping ? 'jump' : CLIP_OF[this.mood]];
    const at = calm.matches ? 0 : Math.floor((((now - (isJumping ? this.jumps : this.start)) / 1000 / seconds) % 1 + 1) % 1 * count), i = first + at;
    if (this.last === i) return;
    this.last = i;
    const { image } = this.sheet, w = image.naturalWidth / 12, h = image.naturalHeight / 8, pen = this.canvas.getContext('2d');
    pen.imageSmoothingEnabled = !this.sheet.isPixel;
    pen.imageSmoothingQuality = 'high';
    pen.clearRect(0, 0, this.canvas.width, this.canvas.height);
    pen.drawImage(image, (i % 12) * w, Math.floor(i / 12) * h, w, h, 0, 0, this.canvas.width, this.canvas.height);
  }
}

const seen = new IntersectionObserver(entries => { for (const entry of entries) entry.target.puppet.isVisible = entry.isIntersecting; }, { rootMargin: '80px' });
export function paintAll(now = clock.now(), all = false) { for (const puppet of puppets) if (all || puppet.isVisible) puppet.paint(now); }
addEventListener('resize', () => { for (const puppet of puppets) if (puppet.sheet) puppet.fit(); });

// MARK: What chats mean. The same rules as in Status.swift and Words.swift. Times are in seconds.

export function read(chats, now) {
  const rank = { ended: 0, waiting: 1, working: 2 };
  const sorted = [...chats].sort((a, b) => rank[b.state] - rank[a.state] || b.at - a.at), leading = sorted[0];
  const count = state => chats.filter(chat => chat.state === state).length;
  return { chats: sorted, leading, mood: moodOf(leading, now), working: count('working'), waiting: count('waiting'), age: leading?.state === 'ended' ? shortAge(now - leading.at) : '' };
}

export function moodOf(chat, now) {
  if (!chat) return 'faded';
  if (chat.state !== 'ended') return chat.state;
  const ago = now - chat.at;
  return ago >= 10800 ? 'faded' : chat.failed ? 'dizzy' : ago < 300 ? 'cheering' : ago < 1800 ? 'resting' : 'asleep';
}

export const shortAge = s => s < 60 ? 'now' : s < 3600 ? `${Math.floor(s / 60)}m` : s < 86400 ? `${Math.floor(s / 3600)}h` : `${Math.floor(s / 86400)}d`;
const span = s => s < 3600 ? `${Math.floor(s / 60)} min` : s < 86400 ? `${Math.floor(s / 3600)} h` : `${Math.floor(s / 86400)} d`;

export function short(status, now) {
  const { leading, working } = status;
  if (!leading) return 'Not used yet';
  const ago = now - leading.at;
  if (leading.state === 'working') return working > 1 ? `${working} chats working` : ago < 60 ? 'Working' : `Working ${span(ago)}`;
  if (leading.state === 'waiting') return 'Your turn';
  return (leading.failed ? 'Stopped ' : 'Done ') + (ago < 60 ? 'just now' : `${span(ago)} ago`);
}

export function long(chat, now) {
  const ago = now - chat.at;
  if (chat.state === 'waiting') return 'waiting for you';
  if (chat.state === 'working') return ago < 60 ? 'just started' : `working for ${span(ago)}`;
  return (chat.failed ? 'stopped ' : 'finished ') + (ago < 60 ? 'just now' : `${span(ago)} ago`);
}
