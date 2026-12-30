import { AGENTS, NAMES, STYLES, COLORS, W, H, Puppet, paintAll, clock, calm, sheet } from './creatures.js';
import { Scene, NAME, dotSize } from './scene.js';
import { Notch, statusOf } from './notch.js';

const $ = (selector, root = document) => root.querySelector(selector), $$ = (selector, root = document) => [...root.querySelectorAll(selector)];
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const pick = list => list[Math.floor(Math.random() * list.length)];
const notch = new Notch($('#notch'));

// MARK: The visitor's own agents. Times are in seconds, and can be skipped.

let skipped = 0, nextId = 0;
const now = () => performance.now() / 1000 + skipped;
const mine = {
  claude: [{ id: 'c0', title: 'Tidy up the photo importer', state: 'working', at: now() - 754 }, { id: 'c1', title: 'Rename the old icons', state: 'ended', at: now() - 9000 }],
  gpt: [{ id: 'g0', title: 'Write tests for the parser', state: 'ended', at: now() - 130 }, { id: 'g1', title: 'Explain this stack trace', state: 'ended', at: now() - 16000 }],
  gemini: [{ id: 'a0', title: 'Plan the trip to Kyoto', state: 'ended', at: now() - 4430 }],
};
const jumps = new Set();
const TASKS = {
  claude: ['Tidy up the photo importer', 'Find out why login is slow', 'Rename everything called temp', 'Make the button rounder'],
  gpt: ['Write tests for the parser', 'Delete what nobody uses', 'Update the dependencies', 'Fix the flaky test'],
  gemini: ['Plan the trip to Kyoto', 'Draw a map of the code', 'Summarize 40 open tabs', 'Translate the menu'],
};
let given = 0;

function finish(agent, chat) {
  if (chat.state === 'ended') return;
  chat.state = 'ended';
  chat.at = now();
  jumps.add(agent);
  write(agent, 'good', `✓ done: ${chat.title}`);
}

function assign(agent, title = TASKS[agent][given++ % 4], seconds = 5 + Math.random() * 4) {
  const chat = { id: `n${nextId++}`, title, state: 'working', at: now() };
  mine[agent] = [chat, ...mine[agent]].slice(0, 8);
  write(agent, 'me', title);
  // Codex likes to ask before it deletes something.
  if (agent === 'gpt' && title.startsWith('Delete')) setTimeout(() => {
    if (chat.state !== 'working') return;
    chat.state = 'waiting';
    chat.at = now();
    write(agent, 'ask', '? Delete 12 files. Is that okay?');
    dress(agent);
  }, 2600);
  else setTimeout(() => { finish(agent, chat); dress(agent); }, seconds * 1000);
  dress(agent);
  return chat;
}

function skip(seconds) {
  for (const agent of AGENTS) for (const chat of mine[agent]) if (chat.state === 'working') finish(agent, chat);
  skipped += seconds;
  AGENTS.forEach(dress);
}

// MARK: One evening, told by scrolling. Minutes after 5 pm.

const EVENING = {
  claude: [[0, 'working', 'Tidy up the photo importer'], [14, 'waiting'], [20, 'working'], [44, 'ended']],
  gpt: [[0, 'working', 'Write tests for the parser'], [12, 'ended']],
  gemini: [[0, 'working', 'Plan the trip to Kyoto'], [34, 'ended']],
};
const STOPS = [[0.07, 0], [0.19, 7], [0.24, 12], [0.36, 13.9], [0.4, 14.2], [0.52, 19.5], [0.56, 34], [0.66, 43], [0.72, 60], [0.82, 150], [0.9, 330], [1, 372]];
const CAPTIONS = $$('.caption').map(node => ({ node, from: +node.dataset.from, to: +node.dataset.to }));

function minutesAt(p) {
  let i = 0;
  while (i < STOPS.length - 2 && p > STOPS[i + 1][0]) i++;
  const [a, x] = STOPS[i], [b, y] = STOPS[i + 1];
  return x + (y - x) * clamp((p - a) / (b - a));
}

function eveningChats(agent, minutes) {
  const step = EVENING[agent].findLast(([at]) => at <= minutes);
  return [{ id: agent, title: EVENING[agent][0][2], state: step[1], at: step[0] * 60 }];
}

const evening = $('#evening'), screen = $('.screen');
const scene = new Scene($('#land'), { hasWords: true }), dawn = new Scene($('#dawn'), { name: '', floor: 0.12 });
const big = {}, morning = {};
let told = false, progress = 0, minutes = 0, sky = 0.22, sway = 0;

for (const agent of AGENTS) {
  const button = Object.assign(document.createElement('button'), { className: 'big', type: 'button' });
  button.setAttribute('aria-label', `Give ${NAMES[agent]} something to do`);
  const canvas = button.appendChild(document.createElement('canvas')), flag = button.appendChild(Object.assign(document.createElement('span'), { className: 'flag' }));
  button.onclick = () => { if (!told) assign(agent); else big[agent].puppet.feel(big[agent].puppet.mood, true); };
  screen.insertBefore(button, $('.sky'));
  big[agent] = { button, flag, puppet: new Puppet(canvas, agent) };

  const early = Object.assign(document.createElement('button'), { className: 'big', type: 'button' });
  early.setAttribute('aria-label', NAMES[agent]);
  $('.morning').insertBefore(early, $('.get'));
  morning[agent] = { button: early, puppet: new Puppet(early.appendChild(document.createElement('canvas')), agent) };
  morning[agent].puppet.feel('cheering');
  early.onclick = () => morning[agent].puppet.feel('cheering', true);
}

function layOut() {
  const width = screen.clientWidth, height = screen.clientHeight, dot = dotSize(width, height);
  scene.fit(width, height, dot);
  AGENTS.forEach((agent, i) => {
    const middle = scene.left + NAME.width * (2 * i + 1) / 6;
    big[agent].button.style.cssText = `left:${Math.round(middle - W / 2) * dot}px;top:${(scene.top - 60) * dot}px;width:${W * dot}px;height:${H * dot}px`;
    big[agent].puppet.fit();
  });
  const box = $('.morning'), step = Math.max(1, Math.floor(Math.min(dot, box.clientWidth / 210) * devicePixelRatio)) / devicePixelRatio;
  dawn.fit(box.clientWidth, box.clientHeight, step);
  AGENTS.forEach((agent, i) => {
    morning[agent].button.style.cssText = `left:${Math.round(dawn.w / 2 + (i - 1) * Math.min(76, dawn.w / 3.4) - W / 2) * step}px;top:${(dawn.ground - 58) * step}px;width:${W * step}px;height:${H * step}px`;
    morning[agent].puppet.fit();
  });
  painted = -1;
}

// MARK: Three made-up chats

const desks = {};
const ACCENTS = { claude: '#ff9a72', gpt: '#8f9dff', gemini: '#6fd3b4' };
for (const agent of AGENTS) {
  const desk = Object.assign(document.createElement('div'), { className: 'desk steps' });
  desk.style.setProperty('--mine', ACCENTS[agent]);
  desk.innerHTML = `<header>${NAMES[agent]}</header><div class="log" aria-live="polite"></div><div class="row"></div>`;
  $('.desks').append(desk);
  desks[agent] = { log: $('.log', desk), row: $('.row', desk) };
  const send = Object.assign(document.createElement('button'), { className: 'button small steps', type: 'button' });
  const yes = Object.assign(document.createElement('button'), { className: 'button second small steps', type: 'button', textContent: 'Yes, go on', hidden: true });
  send.onclick = () => assign(agent, agent === 'gpt' && !desks.gpt.hasAsked ? (desks.gpt.hasAsked = true, 'Delete what nobody uses') : undefined);
  yes.onclick = () => {
    const chat = mine[agent].find(chat => chat.state === 'waiting');
    if (!chat) return;
    chat.state = 'working';
    chat.at = now();
    write(agent, 'me', 'yes, go on');
    setTimeout(() => { finish(agent, chat); dress(agent); }, 3500);
    dress(agent);
  };
  desks[agent].row.append(send, yes);
  desks[agent].send = send;
  desks[agent].yes = yes;
  [...mine[agent]].reverse().forEach(chat => { write(agent, 'me', chat.title); write(agent, chat.state === 'ended' ? 'good' : '', chat.state === 'ended' ? '✓ done' : '… working'); });
  dress(agent);
}

function write(agent, className, text) {
  const log = desks[agent]?.log;
  if (!log) return;
  log.append(Object.assign(document.createElement('p'), { className, textContent: text }));
  while (log.children.length > 6) log.firstChild.remove();
}

function dress(agent) {
  const { send, yes } = desks[agent], busy = mine[agent].filter(chat => chat.state === 'working').length;
  send.textContent = busy > 2 ? 'That’s plenty' : busy ? 'One more' : 'Give it work';
  send.disabled = busy > 2;
  yes.hidden = !mine[agent].some(chat => chat.state === 'waiting');
}

$('#skip').onclick = () => skip(1800);
function choice(root, change) {
  const options = $$('button', root);
  options.forEach((option, i) => {
    option.setAttribute('role', 'radio');
    const choose = () => { options.forEach(other => { other.setAttribute('aria-checked', other === option); other.tabIndex = other === option ? 0 : -1; }); change(option.dataset.value); };
    option.onclick = choose;
    option.onkeydown = event => {
      const step = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[event.key];
      if (step) { event.preventDefault(); const next = options[(i + step + options.length) % options.length]; next.focus(); next.click(); }
    };
    option.tabIndex = option.getAttribute('aria-checked') === 'true' ? 0 : -1;
  });
}
choice($('#detail'), detail => notch.setDetail(detail));

// MARK: What they do

for (const [i, item] of $$('.moods li').entries()) {
  const puppet = new Puppet($('canvas', item), AGENTS[i % 3]), mood = item.dataset.mood;
  puppet.feel(mood);
  item.puppet = puppet;
  $('b', item).style.color = COLORS[mood];
  if (mood === 'cheering') { item.onpointerenter = () => puppet.feel(mood, true); setInterval(() => { if (puppet.isVisible) puppet.feel(mood, true); }, 6000); }
}

// MARK: Styles. A new one is put on everywhere at once.

const closet = {};
for (const [y, agent] of AGENTS.entries()) {
  const rack = Object.assign(document.createElement('div'), { className: 'rack steps' });
  rack.style.setProperty('--mine', ACCENTS[agent]);
  rack.innerHTML = `<button class="stage" type="button" aria-label="Make ${NAMES[agent]} jump"><canvas></canvas></button><h3>${NAMES[agent]}</h3><p class="worn" aria-live="polite">Pixel</p><div class="swatches" role="radiogroup" aria-label="Style of ${NAMES[agent]}">${Object.entries(STYLES).map(([style, name], x) => `<button type="button" data-value="${style}" aria-checked="${x === 0}" aria-label="${name}" title="${name}" style="--x:${x};--y:${y}"></button>`).join('')}</div>`;
  $('.closet').append(rack);
  const puppet = new Puppet($('canvas', rack), agent);
  puppet.feel('resting');
  $('.stage', rack).onclick = () => puppet.feel('resting', true);
  closet[agent] = { rack, puppet };
  choice($('.swatches', rack), style => wear(agent, style));
}

async function wear(agent, style) {
  const { rack, puppet } = closet[agent];
  $('.worn', rack).textContent = STYLES[style];
  rack.wanted = style;
  await sheet(agent, style).ready;
  if (rack.wanted !== style) return;
  for (const one of [puppet, big[agent].puppet, morning[agent].puppet, ...$$('.moods li').map(item => item.puppet).filter(one => one.agent === agent)]) one.wear(style);
  notch.wear(agent, style);
  puppet.feel('resting', true);
}
const dressAll = style => AGENTS.forEach(agent => $(`[data-value="${style()}"]`, closet[agent].rack).click());
$('#surprise').onclick = () => dressAll(() => pick(Object.keys(STYLES)));
$('#pixel').onclick = () => dressAll(() => 'pixel');

// MARK: Getting it

for (const link of $$('[data-download]')) link.addEventListener('click', () => {
  $('#started').textContent = 'It’s on its way. The next two steps are for when it has arrived.';
  AGENTS.forEach((agent, i) => setTimeout(() => morning[agent].puppet.feel('cheering', true), i * 180));
  if (!link.closest('.get')) setTimeout(() => $('#get').scrollIntoView(), 500);
});

// MARK: Every frame

const clockFace = $('.menubar time'), clockText = new Intl.DateTimeFormat('en', { hour: 'numeric', minute: '2-digit' });
const timeAt = minutes => clockText.format(new Date(2026, 0, 1, 17, Math.floor(minutes)));
let painted = -1, lastTold = {}, lastShown = '', pointer = 0;
addEventListener('pointermove', event => { pointer = event.clientX / innerWidth - 0.5; });

function readScroll() {
  const box = evening.getBoundingClientRect(), length = box.height - innerHeight;
  progress = clamp(-box.top / length);
  told = progress > 0.045 && box.bottom > innerHeight * 0.4;
  minutes = minutesAt(progress);
  evening.classList.toggle('told', progress > 0.045);
  for (const { node, from, to } of CAPTIONS) {
    const isOn = progress >= from && progress < to;
    node.classList.toggle('on', isOn);
    if (isOn) $('.clock', node).textContent = timeAt(minutes);
  }
  const aim = $('#try').getBoundingClientRect();
  notch.hold('page', aim.top < innerHeight * 0.3 && aim.bottom > innerHeight * 0.62);
}

function update() {
  const time = told ? minutes * 60 : now(), statuses = {};
  for (const agent of AGENTS) {
    const chats = told ? eveningChats(agent, minutes) : mine[agent];
    let jumped = jumps.delete(agent);
    if (told) {
      const state = chats[0].state;
      jumped = lastTold[agent] === 'working' && state === 'ended' && time - chats[0].at < 900;
      lastTold[agent] = state;
    }
    const status = statuses[agent] = statusOf(chats, time, jumped), { puppet, flag, button } = big[agent];
    puppet.feel(status.mood, jumped);
    button.style.setProperty('--mood', COLORS[status.mood]);
    const words = status.mood === 'working' ? (status.working > 1 ? `×${status.working}` : '') : status.mood === 'waiting' ? '' : status.age;
    if (flag.textContent !== words) flag.textContent = words;
  }
  notch.show(statuses, time);
  notch.place();
  const face = told ? timeAt(minutes) : clockText.format(new Date());
  if (face !== lastShown) clockFace.textContent = lastShown = face;
}

function frame(time) {
  // The land only needs a few new pictures a second.
  const beat = calm.matches ? 0 : Math.floor(time / 150), key = `${beat} ${progress.toFixed(4)}`;
  if (key !== painted) {
    painted = key;
    sway += (pointer - sway) * 0.3;
    const box = evening.getBoundingClientRect();
    if (box.bottom > 0) {
      const p = progress, night = p < 0.07 ? 0.22 : clamp(0.22 + (p - 0.07) * 0.86);
      scene.draw(night, beat * 0.15, sway * 3 + p * 6);
    }
    const early = $('.morning').getBoundingClientRect();
    if (early.top < innerHeight) dawn.draw(1.35 + 0.65 * clamp((innerHeight - early.top) / Math.min(early.height, innerHeight * 1.1)), beat * 0.15, sway * 3);
  }
  paintAll(clock.now());
  requestAnimationFrame(frame);
}

addEventListener('scroll', () => { const was = told; readScroll(); if (told || was) update(); }, { passive: true });
addEventListener('resize', () => { layOut(); readScroll(); });
new ResizeObserver(layOut).observe($('.morning'));
setInterval(update, 250);
layOut();
readScroll();
update();
requestAnimationFrame(frame);
