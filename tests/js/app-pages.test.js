/* SF-APP-DESIGN-A-1: how the five pages open and close (design section 11,
 * hard rule 10). The page's own click, keyboard and input handlers run here
 * over a stand-in document:
 * - each part that opens has a visible way back, and Escape does the same:
 *   the details, a line of What happened, a work type, the search, a dialog,
 *   and on a phone the job that covers the list;
 * - a new selection closes what was open in the old one;
 * - Read again starts one read, or says why it starts none.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, liftConst, test, eq, ok, run, REPO } = require('./_harness');

const PAGE = 'src/app/index.html';
const app = liftPage(PAGE).app;
const DEMO = JSON.parse(fs.readFileSync(path.join(REPO, 'src/app/demo/demo-snapshot.json'), 'utf8')).repositories[0];

function setup(phone, extra) {
  const els = {}, on = {};
  global.document = {
    getElementById: id => (els[id] || (els[id] = { id, innerHTML: '', value: '', className: '', scrollTop: 0, focused: 0, focus() { this.focused++; } })),
    querySelector: () => null, contains: () => false, activeElement: null, title: '',
    addEventListener(type, fn) { (on[type] = on[type] || []).push(fn); },
  };
  global.window = { matchMedia: q => ({ matches: phone && q.includes('860') }), location: { hash: '' }, history: { replaceState(a, b, url) { global.window.location.hash = url; } } };
  global.setTimeout = () => 0;
  global.clearTimeout = () => { };
  global.ui = Object.assign(liftConst(PAGE, 'ui'), { source: { kind: 'snapshot' }, entry: JSON.parse(JSON.stringify(DEMO)), repository: DEMO.repository }, extra);
  app.wireParts(global.document, global.ui, app.closePart);
  app.paint();
  const fire = (type, ev) => { for (const fn of on[type] || []) { fn(ev); } };
  const click = attrs => {
    const el = { getAttribute: k => (k in attrs ? attrs[k] : null) };
    const target = { closest: sel => (Object.keys(attrs).some(k => sel === '[' + k + ']') ? el : null) };
    fire('click', { target });
    return app.onClick({ target });
  };
  return { els, click, escape: () => fire('keydown', { key: 'Escape', preventDefault() { } }), type: q => app.onInput({ target: { value: q, getAttribute: k => (k === 'data-i' ? 'gq' : null) } }) };
}
const pick = v => ({ 'data-a': 'pick', 'data-v': String(v) });

test('Show details opens and closes with its button and with Escape', () => {
  for (const back of ['button', 'escape']) {
    const p = setup(false);
    p.click(pick(109));
    ok(!p.els.detail.innerHTML.includes('Checks before the merge'), 'the simple view first');
    p.click({ 'data-a': 'details' });
    ok(p.els.detail.innerHTML.includes('Checks before the merge') && p.els.detail.innerHTML.includes('>Hide details<'), 'the details, with the way back');
    if (back === 'button') { p.click({ 'data-a': 'details' }); } else { p.escape(); }
    ok(!p.els.detail.innerHTML.includes('Checks before the merge') && p.els.detail.innerHTML.includes('>Show details<'), back + ' closes them');
    ok(p.els.detail.innerHTML.includes('<span>Job 109</span>'), 'the job stays open');
  }
});

test('one line of What happened opens in place, a second one takes its place, and Escape closes it', () => {
  const p = setup(false);
  p.click(pick(109));
  const keys = () => [...p.els.detail.innerHTML.matchAll(/data-a="event" data-v="([^"]+)" aria-expanded="(true|false)"/g)].map(m => [m[1], m[2]]);
  const all = keys();
  ok(all.length > 2 && all.every(k => k[1] === 'false'), 'each line is closed: ' + JSON.stringify(all));
  p.click({ 'data-a': 'event', 'data-v': all[0][0] });
  eq(keys().filter(k => k[1] === 'true').map(k => k[0]), [all[0][0]], 'the first line is open');
  p.click({ 'data-a': 'event', 'data-v': all[1][0] });
  eq(keys().filter(k => k[1] === 'true').map(k => k[0]), [all[1][0]], 'only the second one is open');
  p.escape();
  eq([keys().filter(k => k[1] === 'true'), global.ui.open], [[], []], 'Escape');
  p.click({ 'data-a': 'event', 'data-v': all[1][0] });
  p.click({ 'data-a': 'event', 'data-v': all[1][0] });
  eq(global.ui.open, [], 'the same line again closes it');
});

test('a work type opens in Settings, with Close and Escape', () => {
  const p = setup(false);
  p.click({ 'data-a': 'nav', 'data-s': 'settings' });
  p.click(pick('work-types'));
  p.click({ 'data-a': 'type', 'data-v': 'claude-code-pc-builder' });
  ok(p.els.detail.innerHTML.includes('data-close="type"'), 'its Close button');
  p.escape();
  ok(!p.els.detail.innerHTML.includes('data-close="type"') && global.ui.place === 'settings', 'Escape closes it, and the page stays');
});

test('another job and another page start with the simple view', () => {
  const p = setup(false);
  p.click({ 'data-a': 'details' });
  p.click(pick(109));
  eq(global.ui.open, [], 'another job');
  eq(global.window.location.hash, '#jobs/109', 'the address names it');
  p.click({ 'data-a': 'details' });
  p.type('the');
  p.click({ 'data-a': 'nav', 'data-s': 'history' });
  eq([global.ui.open, global.ui.search, global.ui.place], [[], '', 'history'], 'another page');
  p.click({ 'data-a': 'nav', 'data-s': 'jobs' });
  ok(p.els.detail.innerHTML.includes('<span>Job 109</span>'), 'Jobs still has the job that was open');
});

test('Find a job takes the place of the list; Close, Escape and an empty field give the list back', () => {
  const p = setup(false);
  const isList = () => p.els.rows.innerHTML.includes('Your actions');
  for (const back of [() => p.click({ 'data-close': 'search' }), () => p.escape(), () => p.type('')]) {
    p.type('export');
    ok(!isList() && p.els.rows.innerHTML.includes('data-close="search"'), 'the results, with Close');
    p.click(pick(112));
    ok(!isList() && p.els.detail.innerHTML.includes('<span>Job 112</span>'), 'a result opens, and the results stay');
    back();
    ok(isList() && global.ui.search === '', 'the list again');
  }
});

test('on a phone a job covers the list, and its Back button and Escape go back; on a wide page nothing covers', () => {
  for (const back of ['button', 'escape']) {
    const p = setup(true);
    eq(p.els.work.className, 'work', 'the list first');
    p.click(pick(109));
    eq(p.els.work.className, 'work open', 'the job covers it');
    ok(p.els.detail.innerHTML.includes('data-close="detail">Back to all jobs<'), 'with its way back');
    p.click({ 'data-a': 'details' });
    if (back === 'button') { p.click({ 'data-close': 'detail' }); } else { p.escape(); ok(p.els.work.className === 'work open', 'Escape closes the details first'); p.escape(); }
    eq(p.els.work.className, 'work', back + ' goes back to the list');
  }
  const wide = setup(false);
  wide.click(pick(109));
  eq([wide.els.work.className, global.ui.open], ['work', []], 'a wide page');
});

test('a dialog takes the focus when it opens, and a new read does not move it', () => {
  const p = setup(false, { source: { kind: 'server' }, served: true });
  const first = { focused: 0, focus() { this.focused++; } };
  global.document.querySelector = sel => (sel.includes('[data-part="pause"]') ? first : null);
  p.click({ 'data-open': 'pause' });
  eq(first.focused, 1, 'the first control of the dialog');
  app.paint(true);
  eq(first.focused, 1, 'a read paints, and the focus stays where the owner put it');
});

test('Read again starts one read, and says why when the last one is new', () => {
  let reads = 0;
  const server = readAt => {
    const p = setup(false, { source: { kind: 'server' }, served: true, session: { ok: true, token: 'a1'.repeat(32) } });
    global.ui.entry.readAt = new Date(readAt).toISOString();
    global.ui.source = { kind: 'server' };
    global.openServerSource = () => { reads++; return new Promise(() => { }); };
    return p;
  };
  let p = server(Date.now() - 10000);
  p.click({ 'data-a': 'read' });
  eq(reads, 0, 'a read 10 seconds old');
  ok(p.els.toasthost.innerHTML.includes('less than 30 seconds ago'), 'the message says why');
  p = server(Date.now() - 60000);
  p.click({ 'data-a': 'read' });
  p.click({ 'data-a': 'read' });
  eq(reads, 1, 'a read 60 seconds old: one read, also for two clicks');
});

run('app pages');
