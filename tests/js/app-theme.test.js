/* SF-APP-DESIGN-A-1: Settings, Appearance (design section 11, The look). The
 * page opens dark until the owner chooses Light, Dark or Match this PC, and the
 * choice lasts to the next start, which has another port. The page's own
 * handlers run here over a stand-in document with a stand-in cookie jar:
 * - the first start is dark, whatever the browser says;
 * - each choice shows at once, is one checked radio, and is kept;
 * - the next start has the choice before the first paint;
 * - any other text in the cookie is no choice;
 * - a browser that refuses the cookie still shows the choice, and says so.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, liftConst, test, eq, ok, run, REPO } = require('./_harness');

const PAGE = 'src/app/index.html';
const SRC = fs.readFileSync(path.join(REPO, PAGE), 'utf8').replace(/\r\n/g, '\n');
const app = liftPage(PAGE).app;
const DEMO = JSON.parse(fs.readFileSync(path.join(REPO, 'src/app/demo/demo-snapshot.json'), 'utf8')).repositories[0];

/* The script of the head, which runs before the browser paints. */
const HEAD = SRC.slice(0, SRC.indexOf('<body>')).match(/<script>([\s\S]*?)<\/script>/)[1];

/* One start of the page. jar: the cookies of 127.0.0.1, which every port has.
 * jar null: the browser refuses each read and write. */
function start(jar) {
  const els = {}, page = { els, look: null, sent: [] };
  global.document = {
    documentElement: { setAttribute(k, v) { if (k === 'data-theme') { page.look = v; } } },
    getElementById: id => (els[id] || (els[id] = { id, innerHTML: '', value: '', className: '', focus() { } })),
    querySelector: () => null, contains: () => false, activeElement: null, title: '',
    get cookie() { if (!jar) { throw new Error('SecurityError'); } return Object.entries(jar).map(x => x.join('=')).join('; '); },
    set cookie(text) { if (!jar) { throw new Error('SecurityError'); } page.sent.push(text); const [k, v] = text.split(';')[0].split('='); jar[k] = v; },
  };
  global.window = { matchMedia: () => ({ matches: false }), location: { hash: '#settings/appearance' }, history: { replaceState() { } } };
  global.setTimeout = () => 0;
  global.clearTimeout = () => { };
  new Function(HEAD)();
  page.first = page.look;
  global.ui = Object.assign(liftConst(PAGE, 'ui'), { source: { kind: 'snapshot' }, entry: JSON.parse(JSON.stringify(DEMO)), repository: DEMO.repository, place: 'settings' });
  global.ui.sel.settings = 'appearance';
  global.ui.theme = app.keptTheme() || 'dark';
  app.paint();
  page.choose = value => app.onChange({ target: { name: 'theme', value } });
  page.checked = () => [...els.detail.innerHTML.matchAll(/<input type="radio" name="theme" value="(\w+)" checked> ([^<]+)/g)].map(m => m.slice(1));
  return page;
}

test('the first start is Dark, whatever the browser says, and nothing says that the choice is kept', () => {
  const p = start({});
  eq([p.first, p.checked(), p.sent], ['dark', [['dark', 'Dark']], []], 'dark, and no cookie before a choice');
  ok(!/next start/.test(p.els.detail.innerHTML), 'no words about the next start');
  ok(p.els.detail.innerHTML.includes('<legend class="sr">Appearance</legend>'), 'the group has its name for a screen reader');
  eq([...p.els.detail.innerHTML.matchAll(/<label><input type="radio"[^>]*> ([^<]+)<\/label>/g)].map(m => m[1]), ['Light', 'Dark', 'Match this PC'], 'three choices, in words');
  const rows = [...p.els.rows.innerHTML.matchAll(/data-v="([\w-]+)"/g)].map(m => m[1]);
  eq(rows[rows.length - 1], 'appearance', 'the last part of the list');
});

for (const [value, label] of [['light', 'Light'], ['dark', 'Dark'], ['pc', 'Match this PC']]) {
  test(label + ' shows at once, and the next start on another port has it before the first paint', async () => {
    const jar = {}, p = start(jar);
    await p.choose(value);
    eq([p.look, p.checked()], [value, [[value, label]]], 'at once');
    eq(p.sent, ['sf-theme=' + value + '; Max-Age=31536000; Path=/; SameSite=Strict'], 'one cookie, with one word');
    ok(p.els.detail.innerHTML.includes('The next start has this look too.'), 'the part says so');
    ok(new RegExp('<b>Appearance</b><small>' + label + '</small>').test(p.els.rows.innerHTML), 'the list says it');
    const next = start(jar);
    eq([next.first, next.checked()], [value, [[value, label]]], 'the next start');
  });
}

test('any other text in the cookie is no choice: the start is Dark', () => {
  for (const bad of ['', 'blue', 'lightx', 'LIGHT', '<img>', 'light dark']) { eq([bad, start({ 'sf-theme': bad }).first], [bad, 'dark'], 'the cookie'); }
  eq(start({ 'other-sf-theme': 'light' }).first, 'dark', 'another cookie');
  eq(start({ one: '1', 'sf-theme': 'light', two: '2' }).first, 'light', 'beside other cookies');
});

test('a browser that refuses the cookie shows the choice for the open page, and says what the next start is', async () => {
  const p = start(null);
  eq(p.first, 'dark', 'the start');
  await p.choose('light');
  eq([p.look, p.checked()], ['light', [['light', 'Light']]], 'the choice');
  ok(p.els.detail.innerHTML.includes('The browser does not keep this choice. The next start is Dark.'), 'the words');
});

test('a value that is no choice changes nothing', async () => {
  const p = start({});
  await p.choose('blue');
  eq([p.look, p.sent], ['dark', []], 'no change');
});

test('only the choice Match this PC lets the browser decide', () => {
  const css = SRC.match(/<style>([\s\S]*?)<\/style>/)[1].replace(/\/\*[\s\S]*?\*\//g, '');
  eq(/prefers-color-scheme/.test(css), false, 'no media rule decides');
  eq([...css.matchAll(/(:root[^{]*)\{\s*color-scheme: ([^;]+);/g)].map(m => [m[1].trim(), m[2]]), [[':root', 'dark'], [':root[data-theme="light"]', 'light'], [':root[data-theme="pc"]', 'light dark']], 'the three looks');
  const colours = [...css.matchAll(/--[a-z-]+: ([^;]*#[^;]*);/g)].map(m => m[1]);
  ok(colours.length === 14 && colours.every(c => /^light-dark\(#[0-9a-f]{6}, #[0-9a-f]{6}\)$/.test(c)), 'each colour has both');
});

run('app theme');
