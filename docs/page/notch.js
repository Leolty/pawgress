// The notch at the top of the page, and the panel it grows into. It looks and behaves like the one in the app.
import { AGENTS, NAMES, COLORS, Puppet, read, short, long } from './creatures.js';

const make = (tag, className, parent, text) => {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text) node.textContent = text;
  parent?.append(node);
  return node;
};

const LIMITS = { claude: [['5h', 0.78, 'resets in 3 h'], ['week', 0.75, 'resets in 4 days']], gpt: [['5h', 0.08, 'resets in 33 min'], ['week', 0.89, 'resets in 5 days']], gemini: [['5h', 1, 'not started'], ['week', 0.88, 'resets in 3 days']] };
const SYMBOLS = {
  again: '<path d="M13 8a5 5 0 1 1-1.6-3.7M13 2v3.2H9.8"/>',
  pin: '<path d="M6 2h4M6.7 2v4.2L4.8 8.6h6.4L9.3 6.2V2M8 8.6V14"/>',
};

export class Notch {
  constructor(root) {
    this.root = root;
    this.detail = 'standard';
    this.reasons = new Set();
    make('div', 'shape', root);
    this.inside = make('div', 'inside', root);
    const bar = make('div', 'bar', this.inside);
    this.checked = make('span', '', bar, 'Up to date');
    const again = this.tool(bar, 'again', 'Check again now');
    again.onclick = () => { again.classList.remove('spin'); void again.offsetWidth; again.classList.add('spin'); this.checked.textContent = 'Checking…'; setTimeout(() => { this.checked.textContent = 'Up to date'; }, 700); };
    this.pin = this.tool(bar, 'pin', 'Keep open');
    this.pin.onclick = () => this.hold('pin', !this.reasons.has('pin'));
    this.cards = make('div', 'cards', this.inside);
    this.more = make('div', 'more', this.inside);
    this.pets = {};
    for (const agent of AGENTS) {
      const card = make('button', 'card', this.cards);
      card.type = 'button';
      card.onclick = () => { this.chosen = this.chosen === agent ? null : agent; this.fill(); };
      make('i', 'floor', card);
      make('span', 'who', card, NAMES[agent]);
      const answer = make('b', 'answer', card), title = make('span', 'title', card), limits = make('span', 'limits', card);
      for (const [name, left, resets] of LIMITS[agent]) {
        const limit = make('span', left < 0.15 ? 'limit low' : 'limit', limits);
        limit.innerHTML = `<span>${name}</span><em>${Math.round(left * 100)}% left</em><i><u style="width:${left * 100}%"></u></i><small>${resets}</small>`;
      }
      const pet = make('div', 'pet', root), canvas = make('canvas', '', pet), age = make('span', 'age', pet), badge = make('span', 'badge', pet);
      this.pets[agent] = { card, answer, title, pet, age, badge, puppet: new Puppet(canvas, agent) };
    }
    let wait;
    const soon = (open, delay) => { clearTimeout(wait); wait = setTimeout(() => this.hold('pointer', open), delay); };
    root.addEventListener('pointerenter', event => { if (event.pointerType === 'mouse') soon(true, 180); });
    root.addEventListener('pointerleave', event => { if (event.pointerType === 'mouse') soon(false, 220); });
    root.addEventListener('click', event => { if (!this.isOpen) { event.preventDefault(); this.hold('pointer', true); } });
    root.addEventListener('keydown', event => {
      if (event.key === 'Escape') { this.reasons.clear(); this.settle(); root.focus(); }
      if (event.target === root && (event.key === 'Enter' || event.key === ' ')) { event.preventDefault(); this.hold('pointer', !this.isOpen); }
    });
    document.addEventListener('pointerdown', event => { if (!root.contains(event.target)) this.hold('pointer', false); });
    addEventListener('resize', () => this.settle());
    this.settle();
  }

  tool(bar, symbol, label) {
    const button = make('button', 'tool', bar);
    button.type = 'button';
    button.title = label;
    button.setAttribute('aria-label', label);
    button.innerHTML = `<svg viewBox="0 0 16 16" width="15" height="15" aria-hidden="true">${SYMBOLS[symbol]}</svg>`;
    return button;
  }

  /** The panel is open as long as there is a reason: the pointer, the pin, or the part of the page that is about it. */
  hold(reason, isOn) {
    if (isOn === this.reasons.has(reason)) return;
    if (isOn) this.reasons.add(reason); else this.reasons.delete(reason);
    if (!isOn && reason === 'pointer') this.reasons.delete('pin');
    this.settle();
  }

  show(statuses, now) {
    this.statuses = statuses;
    this.now = now;
    for (const agent of AGENTS) {
      const status = statuses[agent], { puppet, pet, age, badge, answer, title, card } = this.pets[agent], also = status.mood === 'working' && status.waiting > 0;
      puppet.feel(status.mood, status.jumps);
      pet.style.setProperty('--mood', COLORS[status.mood]);
      pet.classList.toggle('aged', !!status.age);
      age.textContent = status.age;
      badge.textContent = also ? '!' : status.working > 1 ? status.working : '';
      badge.className = also ? 'badge waits' : 'badge';
      card.style.setProperty('--mood', COLORS[status.mood]);
      card.classList.toggle('bright', ['working', 'waiting', 'cheering', 'dizzy'].includes(status.mood));
      answer.textContent = short(status, now);
      title.textContent = also ? (status.waiting > 1 ? `${status.waiting} chats wait for you` : '1 chat waits for you') : status.leading?.title ?? '';
      title.classList.toggle('waits', also);
    }
    const words = AGENTS.map(agent => `${NAMES[agent]}: ${short(statuses[agent], now)}`).join(', ');
    if (words !== this.words) this.root.setAttribute('aria-label', this.words = words);
    if (this.isOpen) this.fill(false);
  }

  wear(agent, style) { return this.pets[agent].puppet.wear(style); }

  setDetail(detail) { this.detail = detail; this.chosen = null; this.settle(); }

  fill(moves = true) {
    const { statuses, now, detail, chosen } = this, lines = [];
    if (!statuses) return;
    const line = (chat, agent) => lines.push([COLORS[chat.state === 'ended' ? 'asleep' : chat.state], agent && NAMES[agent], chat.title, long(chat, now)]);
    if (detail === 'full') AGENTS.flatMap(agent => statuses[agent].chats.slice(1).map(chat => [chat, agent])).sort((a, b) => b[0].at - a[0].at).slice(0, 4).forEach(([chat, agent]) => line(chat, agent));
    else if (detail === 'standard' && chosen) {
      statuses[chosen].chats.slice(0, 4).forEach(chat => line(chat));
      LIMITS[chosen].forEach(([name, , resets]) => lines.push([null, name, resets, '']));
    }
    const key = JSON.stringify(lines);
    if (key !== this.key) {
      this.key = key;
      this.more.replaceChildren(...lines.map(([color, label, text, state]) => {
        const row = make('p');
        if (color) make('i', '', row).style.background = color;
        if (label) make('b', '', row, label);
        make('span', '', row, text);
        make('em', '', row, state).style.color = color ?? '';
        return row;
      }));
      this.more.hidden = !lines.length;
      moves = true;
    }
    for (const agent of AGENTS) {
      this.pets[agent].card.classList.toggle('chosen', agent === chosen);
      this.pets[agent].card.setAttribute('aria-expanded', agent === chosen);
    }
    if (moves) this.place();
  }

  settle() {
    this.isOpen = this.reasons.size > 0;
    if (!this.isOpen) this.chosen = null;
    this.root.classList.toggle('open', this.isOpen);
    this.root.dataset.detail = this.detail;
    this.pin.classList.toggle('on', this.reasons.has('pin'));
    this.inside.inert = !this.isOpen;
    this.fill(false);
    this.place();
  }

  /** The creatures walk between their places at the notch and on their cards. */
  place() {
    const { root } = this, isSmall = innerWidth < 560, notch = isSmall ? 110 : 185, wing = 28 * 3 + 12, width = Math.min(480, innerWidth - 12);
    root.style.setProperty('--notch', `${notch}px`);
    root.style.setProperty('--panel', `${width}px`);
    const left = this.isOpen ? (innerWidth - width) / 2 : (innerWidth - notch) / 2 - wing;
    root.style.left = `${left}px`;
    root.style.width = `${this.isOpen ? width : wing + notch}px`;
    root.style.height = `${this.isOpen ? this.inside.offsetHeight : 32}px`;
    AGENTS.forEach((agent, i) => {
      const { pet, card } = this.pets[agent];
      if (this.isOpen) pet.style.transform = `translate(${this.cards.offsetLeft + card.offsetLeft + (card.offsetWidth - 54) / 2}px, ${this.cards.offsetTop + 10}px)`;
      else pet.style.transform = `translate(${6.5 + 28 * i}px, ${pet.classList.contains('aged') ? -4.5 : 0.5}px) scale(0.5)`;
    });
  }
}

export const statusOf = (chats, now, jumps) => Object.assign(read(chats, now), { jumps });
