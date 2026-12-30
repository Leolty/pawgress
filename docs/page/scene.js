// A landscape made of dots, from afternoon to night and on to the next morning. One canvas pixel is one dot.

const SKIES = [ // time, sky from top to bottom, hills from far to near, clouds
  [0.00, ['#6fa8f5', '#a9c9ff', '#ffe3cc'], ['#a7c4e8', '#79a7b8', '#4f8a86', '#35695f'], '#ffffff'],
  [0.25, ['#7f7fe0', '#f0a0b4', '#ffd29c'], ['#b48cc0', '#8468ae', '#5a4a92', '#3a3370'], '#ffe6d6'],
  [0.50, ['#3b3486', '#a0589f', '#ff9d80'], ['#7d539c', '#573f86', '#392d68', '#241e4c'], '#e79bb4'],
  [0.75, ['#17153f', '#3a2f74', '#8a4f94'], ['#3f3474', '#2c265a', '#1d1a42', '#13112f'], '#54478c'],
  [1.00, ['#0b0a1f', '#15133a', '#2b2760'], ['#231f4c', '#19173a', '#12102b', '#0c0b1f'], '#2c2858'],
  [1.50, ['#4a4fa8', '#e58ea6', '#ffc98f'], ['#8f74b4', '#64569c', '#443d7c', '#2c295c'], '#ffd9cc'],
  [2.00, ['#7db4ff', '#ffd0bd', '#ffedbd'], ['#a6b4e6', '#78a0c0', '#4e8a92', '#33695f'], '#ffffff'],
];
const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map(v => (v + 0.5) / 16);

const parse = hex => [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16));
const mix = (a, b, u) => a.map((v, i) => v + (b[i] - v) * u);
const KEYS = SKIES.map(([at, sky, hills, cloud]) => ({ at, sky: sky.map(parse), hills: hills.map(parse), cloud: parse(cloud) }));
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const hash = n => { const v = Math.sin(n * 127.1) * 43758.5453; return v - Math.floor(v); };

function palette(t) {
  let i = 0;
  while (i < KEYS.length - 2 && t > KEYS[i + 1].at) i++;
  const a = KEYS[i], b = KEYS[i + 1], u = clamp((t - a.at) / (b.at - a.at));
  return { sky: a.sky.map((c, k) => mix(c, b.sky[k], u)), hills: a.hills.map((c, k) => mix(c, b.hills[k], u)), cloud: mix(a.cloud, b.cloud, u) };
}

// MARK: The name, in blocks of four dots

const BLOCK = 4;
const LETTERS = {
  P: ['####.', '#...#', '#...#', '#...#', '####.', '#....', '#....'], A: ['.###.', '#...#', '#...#', '#...#', '#####', '#...#', '#...#'],
  W: ['#...#', '#...#', '#...#', '#.#.#', '#.#.#', '#.#.#', '.#.#.'], G: ['.###.', '#...#', '#....', '#.###', '#...#', '#...#', '.###.'],
  R: ['####.', '#...#', '#...#', '#...#', '####.', '#..#.', '#...#'], E: ['#####', '#....', '#....', '####.', '#....', '#....', '#####'],
  S: ['.###.', '#...#', '#....', '.###.', '....#', '#...#', '.###.'],
};
export const NAME = { width: 8 * 5 * BLOCK + 7 * 3, height: 7 * BLOCK, depth: 3 };

function makeName(text) {
  const w = NAME.width + 4, h = NAME.height + NAME.depth + 3, mask = new Uint8Array(w * h);
  [...text].forEach((letter, n) => LETTERS[letter].forEach((line, y) => [...line].forEach((dot, x) => {
    if (dot !== '#') return;
    for (let j = 0; j < BLOCK; j++) for (let i = 0; i < BLOCK; i++) mask[(1 + y * BLOCK + j) * w + 2 + n * (5 * BLOCK + 3) + x * BLOCK + i] = 1;
  })));
  const at = (x, y) => x >= 0 && y >= 0 && x < w && y < h && mask[y * w + x];
  const canvas = Object.assign(document.createElement('canvas'), { width: w, height: h }), pen = canvas.getContext('2d'), face = [];
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    // Without its outermost dot, a corner looks round.
    if (at(x, y) && !(!at(x - 1, y) && !at(x, y - 1)) && !(!at(x + 1, y) && !at(x, y - 1)) && !(!at(x - 1, y) && !at(x, y + 1)) && !(!at(x + 1, y) && !at(x, y + 1))) face.push([x, y]);
  }
  const has = new Set(face.map(([x, y]) => y * w + x));
  pen.fillStyle = '#2a1638';
  for (const [x, y] of face) pen.fillRect(x - 1, y - 1, 3, 3 + NAME.depth);
  pen.fillStyle = '#b4506a';
  for (const [x, y] of face) pen.fillRect(x, y, 1, 1 + NAME.depth);
  pen.fillStyle = '#d9707a';
  for (const [x, y] of face) pen.fillRect(x, y, 1, 2);
  const tones = ['#fff4dc', '#ffe7bd', '#ffd49a', '#ffbf80', '#ffa96f', '#ff9468'];
  for (const [x, y] of face) {
    const v = (y - 1) / NAME.height * (tones.length - 1), i = Math.floor(v) + (v % 1 > BAYER[(y % 4) * 4 + x % 4] ? 1 : 0);
    pen.fillStyle = has.has((y - 1) * w + x) ? tones[clamp(i, 0, tones.length - 1)] : '#ffffff';
    pen.fillRect(x, y, 1, 1);
  }
  return canvas;
}

// MARK: The landscape

export class Scene {
  /** `floor` is how much of the height lies below the name. Clouds are faint where there are words. */
  constructor(canvas, { name = 'PAWGRESS', floor = 0.13, hasWords = false } = {}) {
    Object.assign(this, { canvas, floor, hasWords, pen: canvas.getContext('2d'), name: name && makeName(name) });
  }
  /** `scale` is the size of a dot on the page. */
  fit(width, height, scale) {
    this.scale = scale;
    this.w = this.canvas.width = Math.ceil(width / scale);
    this.h = this.canvas.height = Math.ceil(height / scale);
    this.canvas.style.width = `${this.w * scale}px`;
    this.canvas.style.height = `${this.h * scale}px`;
    this.ground = Math.round(this.h * (1 - this.floor));
    this.left = Math.round((this.w - NAME.width) / 2);
    /** Where the creatures stand. */
    this.top = this.name ? this.ground - NAME.height - NAME.depth + 1 : this.ground;
    this.image = this.pen.createImageData(this.w, this.h);
    this.sky = new Uint8ClampedArray(this.image.data.length);
    this.land = new Uint8ClampedArray(this.image.data.length);
    this.skyAt = this.landAt = null;
  }
  draw(t, seconds, shift = 0) {
    const { w, h, pen, image, ground } = this, { sky, hills, cloud } = palette(t);
    let data = this.sky;
    const put = (x, y, c, a = 1) => {
      if (x < 0 || y < 0 || x >= w || y >= h) return;
      const i = (y * w + x) * 4;
      for (let k = 0; k < 3; k++) data[i + k] = a === 1 ? c[k] : data[i + k] + (c[k] - data[i + k]) * a;
      data[i + 3] = 255;
    };
    // The sky only has a few colors. Between two of them, the dots mix. It is kept until the time changes.
    if (this.skyAt !== t) {
      this.skyAt = t;
      const bands = 13, tones = Array.from({ length: bands + 1 }, (_, i) => { const v = i / bands * 2; return v < 1 ? mix(sky[0], sky[1], v) : mix(sky[1], sky[2], v - 1); });
      for (let y = 0, i = 0; y < h; y++) {
        const v = clamp(y / (ground * 0.92)) * bands, base = Math.min(bands - 1, Math.floor(v)), rest = v - base;
        for (let x = 0; x < w; x++, i += 4) {
          const c = tones[rest > BAYER[(y & 3) * 4 + (x & 3)] ? base + 1 : base];
          data[i] = c[0]; data[i + 1] = c[1]; data[i + 2] = c[2]; data[i + 3] = 255;
        }
      }
    }
    data = image.data;
    data.set(this.sky);
    // Stars
    const night = t <= 1 ? clamp((t - 0.55) / 0.3) : clamp((1.4 - t) / 0.3);
    if (night > 0) for (let n = 0; n < w * ground / 230; n++) {
      const x = Math.floor(hash(n) * w), y = Math.floor(hash(n + 0.37) ** 1.4 * ground * 0.85), glow = night * (0.45 + 0.55 * Math.abs(Math.sin(seconds * (0.4 + hash(n + 0.7)) + n)));
      put(x, y, [255, 246, 220], glow);
      if (hash(n + 0.11) > 0.93) for (const [i, j] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) put(x + i, y + j, [255, 246, 220], glow * 0.45);
    }
    // The sun goes down on the right, the moon comes up on the left, and in the morning the sun is back.
    const disc = (cx, cy, r, c, bite) => {
      for (let y = -r - 5; y <= r + 5; y++) for (let x = -r - 5; x <= r + 5; x++) {
        const far = Math.hypot(x, y);
        if (cy + y >= ground) continue;
        if (far <= r && !(bite && Math.hypot(x - r * 0.45, y + r * 0.3) < r * 0.82)) put(Math.round(cx + x), Math.round(cy + y), c);
        else if (!bite && far < r + 5 && BAYER[((y + 64) & 3) * 4 + ((x + 64) & 3)] > (far - r) / 5) put(Math.round(cx + x), Math.round(cy + y), c, 0.3);
      }
    };
    if (t < 0.8) disc(w * (0.8 + t * 0.06), ground * (0.2 + t * 0.95), Math.round(clamp(h * 0.065, 8, 15)), mix([255, 250, 214], [255, 176, 116], clamp(t * 2)));
    if (t > 0.6 && t < 1.45) disc(w * 0.17, ground * (0.75 - clamp((t - 0.6) / 0.35) * 0.53 + clamp((t - 1.1) / 0.3) * 0.6), Math.round(clamp(h * 0.05, 7, 12)), [255, 244, 214], true);
    if (t > 1.4) disc(w * 0.2, ground * (1 - (t - 1.4) * 1.1), Math.round(clamp(h * 0.07, 9, 16)), [255, 250, 220]);
    // Clouds
    for (let n = 0; n < 6; n++) {
      const size = 9 + hash(n + 5) * 13, x0 = ((hash(n + 2) * (w + 90) + seconds * (0.5 + hash(n) * 0.9)) % (w + 90)) - 45, y0 = Math.round(ground * (0.1 + hash(n + 9) * 0.42));
      for (let y = -Math.ceil(size * 0.55); y <= 0; y++) for (let x = -Math.ceil(size * 1.7); x <= size * 1.7; x++) {
        const inside = Math.max(1 - Math.hypot(x / (size * 0.62), y / (size * 0.52)), 1 - Math.hypot((x + size * 0.8) / (size * 0.62), y / (size * 0.33)), 1 - Math.hypot((x - size * 0.75) / (size * 0.7), y / (size * 0.38)));
        const isBehind = this.hasWords && Math.abs(x0 + x - w / 2) < Math.max(w * 0.27, 80) && y0 + y < ground * 0.44;
        if (inside > 0) put(Math.round(x0) + x, y0 + y, cloud, (y > -2 ? 0.45 : inside > 0.12 ? 0.85 : 0.6) * (isBehind ? 0.22 : 1));
      }
    }
    // Hills, the near ones in front. They are kept until the time or the place changes.
    const where = Math.round(shift * 20), key = `${t} ${where}`, lift = h * 0.2;
    data = this.land;
    if (this.landAt !== key) {
      this.landAt = key;
      data.fill(0);
      hills.forEach((color, n) => {
        const move = Math.round(shift * (n + 1) * 5) + n * 173, light = mix(color, [255, 255, 255], night > 0.5 ? 0.08 : 0.2), dark = mix(color, [10, 8, 40], 0.16);
        const height = x => n === 3 ? ground - 1 + Math.round(Math.sin(x * 0.07) * 0.6) : Math.round(ground - lift * (0.95 - n * 0.33) - Math.sin(x * (0.013 + n * 0.007)) * (9 - n * 1.5) - Math.sin(x * (0.031 + n * 0.012) + n) * (5 - n));
        for (let x = 0; x < w; x++) {
          const y0 = height(x + move);
          for (let y = Math.max(0, y0); y < h; y++) {
            const deep = y - y0;
            put(x, y, deep === 0 ? light : deep > 7 + n * 3 && BAYER[(y & 3) * 4 + (x & 3)] > 1.15 - deep / 60 ? dark : color);
          }
        }
        // Trees, and at night a light in some of the houses between them
        if (n === 1 || n === 2) for (let k = 0; k < w / 11; k++) {
          const spot = Math.floor(hash(k + n * 31) * w), y0 = height(spot + move) + 1, tall = 5 + Math.floor(hash(k * 3 + n) * (4 + n * 3));
          if (hash(k + n * 7) > 0.86) {
            for (let y = 0; y < 5; y++) for (let x = 0; x < 6; x++) put(spot + x, y0 - y, y === 4 ? dark : mix(color, [255, 220, 200], 0.25));
            put(spot + 2, y0 - 2, night > 0.2 ? [255, 214, 110] : dark); put(spot + 3, y0 - 2, night > 0.2 ? [255, 214, 110] : dark);
          } else for (let y = 0; y < tall; y++) {
            const half = Math.floor((tall - y) / 2.4 * ((y % 3) / 6 + 0.7));
            for (let x = -half; x <= half; x++) put(spot + x, y0 - y, x < 0 ? mix(color, dark, 0.6) : dark);
          }
        }
        if (n === 3) for (let x = 0; x < w; x++) if (hash(x * 1.7) > 0.72) for (let y = 1; y < 2 + hash(x) * 3; y++) put(x, height(x + move) - y, hash(x + 0.5) > 0.5 ? light : color);
      });
    }
    const from = new Uint32Array(this.land.buffer), to = new Uint32Array(image.data.buffer);
    for (let i = 0; i < from.length; i++) if (from[i]) to[i] = from[i];
    pen.putImageData(image, 0, 0);
    if (!this.name) return;
    pen.fillStyle = 'rgba(16, 10, 40, 0.35)';
    pen.fillRect(this.left - 2, ground + 1, NAME.width + 5, 2);
    // In the dark, the letters are only lit by the moon.
    const dark = Math.round((t <= 1 ? clamp((t - 0.5) / 0.5) : clamp((1.6 - t) / 0.6)) * 20) / 20;
    if (dark !== this.dark) {
      this.dark = dark;
      this.lit ??= Object.assign(document.createElement('canvas'), { width: this.name.width, height: this.name.height });
      const brush = this.lit.getContext('2d');
      brush.globalCompositeOperation = 'copy';
      brush.drawImage(this.name, 0, 0);
      brush.globalCompositeOperation = 'source-atop';
      brush.fillStyle = `rgba(58, 44, 130, ${dark * 0.5})`;
      brush.fillRect(0, 0, this.lit.width, this.lit.height);
    }
    pen.drawImage(this.lit, this.left - 2, ground - NAME.height - NAME.depth - 1);
  }
}

  /** A size for the dots with which the name fits, and every dot has the same number of real pixels. */
  export function dotSize(width, height) {
    const fits = Math.min(width / (NAME.width + 10), height / 176);
    return Math.max(1, Math.floor(fits * devicePixelRatio)) / devicePixelRatio;
  }
