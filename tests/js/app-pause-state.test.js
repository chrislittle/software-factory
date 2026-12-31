/* The foot of the list and the band never show an old pause as the present one
 * (SF-APP-PAUSE-STATE-1, CLAUDE.md hard rule 13).
 *
 * Every test drives the page's own handlers (onClick, closePart,
 * showRepository) with a stand-in document, and reads the foot and the band that the
 * page paints. Start-SfApp is a stand-in fetch: each write waits until the
 * test gives its answer, so the test sets the order of the answers.
 *
 * What it holds:
 * - from the click to the answer, the page says Not known, not the old pause;
 * - an answer that comes after the part closed leaves it Not known;
 * - two writes that ran at the same time never leave On or Off, in any order,
 *   and the next write that runs alone shows its answer again;
 * - a write that never answers counts for a fixed time only, and that time
 *   is not shorter than Start-SfApp can take;
 * - the message at the bottom does not keep an old pause either;
 * - another repository or another source starts at Not known, and an answer
 *   about the repository of Start-SfApp never goes on another source;
 * - the demo keeps its own pause.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { lift, liftConst, liftPage, test, eq, ok, run, REPO } = require('./_harness');

const PAGE = 'src/app/index.html';
const DATA = 'src/app/external/data.js';
global.SERVER = liftConst(DATA, 'SERVER');
global.checkActionAnswer = lift(DATA, 'checkActionAnswer');
const sendOwnerAction = lift(DATA, 'sendOwnerAction');
const app = liftPage(PAGE).app;

const ON = { schemaVersion: 1, action: 'pause', result: 'done', paused: true, lines: ['The pause label is on the control issue #7.'] };
const OFF = { schemaVersion: 1, action: 'resume', result: 'done', paused: false, lines: ['The pause label is not on the control issue #7.'] };
const source = kind => ({ kind, readRepository: async () => ({ result: 'not-known', reason: 'The test reads nothing.', repository: null }) });
const LIST = { result: 'ok', reason: null, repositories: ['contoso/target', 'contoso/other'] };

/* The page on Start-SfApp, or the demo, with the pause the bar shows now.
 * writes holds one entry for each write sent: its action and its answer(). */
function openPage(paused, demo) {
  const els = {};
  const page = { els, writes: [], toasts: [] };
  global.document = {
    getElementById: id => (els[id] || (els[id] = { id, innerHTML: '', value: '', className: '', focus() { } })),
    querySelector: () => null, contains: () => false, activeElement: null, title: '',
  };
  global.window = { matchMedia: () => ({ matches: true }), location: { hash: '' }, history: { replaceState() { } } };
  global.setTimeout = () => 0;
  global.clearTimeout = () => { };
  global.fetch = (url, init) => new Promise(resolve => {
    page.writes.push({ url, action: JSON.parse(init.body).action, answer: doc => resolve({ ok: true, status: 200, text: async () => JSON.stringify(doc) }) });
  });
  global.sendOwnerAction = sendOwnerAction;
  global.ui = liftConst(PAGE, 'ui');
  Object.assign(global.ui, { demo: demo === true, served: !demo, session: { ok: true, token: 'a1'.repeat(32) }, paused,
    source: source(demo ? 'demo' : 'server'), list: LIST, repository: 'contoso/target' });
  app.paint();
  return page;
}
const bar = page => {
  // SF-APP-DESIGN-A-1: the foot has no pause exactly when the pause is Off.
  const m = page.els.foot.innerHTML.match(/Pause: (On|Not known)[ .]/) || (page.els.foot.innerHTML.includes('Pause') ? null : [null, 'Off']);
  if (!m) { throw new Error('the foot of the list has other words for the pause'); }
  // SF-APP-DESIGN-A-1: the band shows the pause too, and only a pause that is On.
  if (page.els.bands.innerHTML.includes('The factory is paused.') !== (m[1] === 'On')) { throw new Error('the band and the foot do not agree'); }
  return m[1];
};
/* The owner opens the Pause part and clicks one action. */
function choose(action) {
  app.openPart('pause');
  return app.onClick({ target: { closest: sel => (sel === '[data-action]' ? { getAttribute: () => action } : null) } });
}

test('from the click to the answer the bar says Not known, then the pause read back', async () => {
  const page = openPage(false);
  eq(bar(page), 'Off', 'before the click');
  const write = choose('pause');
  eq(page.writes.map(w => [w.url, w.action]), [['api/action', 'pause']], 'one write');
  eq(bar(page), 'Not known', 'while the write runs');
  ok(page.els.foot.innerHTML.includes('Not known. Not read after the last action.'), 'and why');
  ok(page.els.parts.innerHTML.includes('The app changes the pause on GitHub.'), 'the part says that the write runs');
  page.writes[0].answer(ON);
  await write;
  eq(bar(page), 'On', 'after the answer');
  ok(page.els.parts.innerHTML.includes('The pause: On.'), 'the part shows the answer');
  ok(page.els.toasthost.innerHTML.includes('The pause: On.'), 'the message shows the answer');
});

test('the part closes before the answer: the bar does not go back to the old pause', async () => {
  const page = openPage(false);
  const write = choose('pause');
  app.closePart('pause');
  eq(bar(page), 'Not known', 'after Close');
  page.writes[0].answer(ON);
  await write;
  eq(bar(page), 'Not known', 'after the late answer');
  app.paint();
  eq(bar(page), 'Not known', 'after the next paint');
});

for (const [name, first, second] of [['the first answer comes first', 0, 1], ['the second answer comes first', 1, 0]]) {
  test('two writes at the same time never leave On or Off: ' + name, async () => {
    const page = openPage(true);
    const writes = [choose('pause')];
    app.closePart('pause');
    writes.push(choose('resume'));
    eq(page.writes.map(w => w.action), ['pause', 'resume'], 'two writes run');
    const docs = [ON, OFF];
    page.writes[first].answer(docs[first]);
    await writes[first];
    eq(bar(page), 'Not known', 'after one answer');
    page.writes[second].answer(docs[second]);
    await writes[second];
    eq(bar(page), 'Not known', 'after both answers');
    const part = page.els.parts.innerHTML;
    ok(part.includes('The pause: Not known.'), 'the part says Not known too');
    ok(part.includes('another pause action ran at the same time'), 'the part says why');
    ok(!part.includes(OFF.lines[0]), 'the part does not show the words of the answer');
    ok(page.els.toasthost.innerHTML.includes('The pause: Not known.'), 'the message says Not known too');
    // Both writes ended: the next one runs alone, and its answer counts.
    app.closePart('pause');
    const third = choose('resume');
    page.writes[2].answer(OFF);
    await third;
    eq(bar(page), 'Off', 'the next write alone');
  });
}

test('a write that stops with an error leaves Not known, and does not block the next write', async () => {
  const page = openPage(true);
  global.sendOwnerAction = async () => { throw new Error('planted'); };
  let error = null;
  try { await choose('resume'); } catch (e) { error = e.message; }
  eq(error, 'planted', 'the error is not hidden');
  eq(bar(page), 'Not known', 'after the error');
  app.closePart('pause');
  global.sendOwnerAction = sendOwnerAction;
  const next = choose('resume');
  page.writes[0].answer(OFF);
  await next;
  eq(bar(page), 'Off', 'the next write counts as alone');
});

test('a write that never answers stops counting at the limit, and not before', async () => {
  const realNow = Date.now;
  let now = Date.parse('2026-12-24T12:00:00Z');
  Date.now = () => now;
  try {
    const page = openPage(false);
    choose('pause'); // this one never answers
    app.closePart('pause');
    const next = async () => {
      const at = page.writes.length;
      const write = choose('resume');
      page.writes[at].answer(OFF);
      await write;
      const shown = [bar(page), page.els.parts.innerHTML.includes('another pause action ran at the same time')];
      app.closePart('pause');
      return shown;
    };
    now += global.PAUSE_WRITE.ms - 1;
    eq(await next(), ['Not known', true], 'just before the limit');
    now += 1;
    eq(await next(), ['Off', false], 'at the limit');
    eq(await next(), ['Off', false], 'and after it');
    eq(global.ui.writes.length, 0, 'the old write is out of the list');
  } finally { Date.now = realNow; }
});

test('the limit covers a write that waits behind one other request of Start-SfApp, and the words cover the limit', () => {
  // Read from the code of Start-SfApp: a change of either limit there must
  // change the page too.
  const only = (file, re) => { const all = [...fs.readFileSync(path.join(REPO, file), 'utf8').matchAll(re)]; eq(all.length, 1, file + ': one limit'); return Number(all[0][1]); };
  const request = only('src/SoftwareFactory/Private/app/AppServer.ps1', /\[int\]\$Seconds = (\d+)\)/g) * 1000;
  const body = only('src/SoftwareFactory/Private/external/AppServerListener.ps1', /\[int\]\$BodyMilliseconds = (\d+)/g);
  ok(request > 0 && body > 0, 'the limits were read');
  ok(global.PAUSE_WRITE.ms >= 2 * (request + body), 'the limit is long enough');
  const minutes = global.PAUSE_WRITE.overlap.join(' ').match(/Wait (\d+) minutes\./);
  ok(minutes && Number(minutes[1]) * 60 * 1000 >= global.PAUSE_WRITE.ms, 'the words do not send the owner back too early');
});

for (const [name, act] of [
  ['another action', async () => { choose('resume'); }],
  ['another repository or source', async () => { await app.showRepository(source('snapshot'), LIST, 'contoso/other'); }],
]) {
  test('the message with the old pause closes at ' + name + ', and takes no focus', async () => {
    const page = openPage(false);
    const write = choose('pause');
    page.writes[0].answer(ON);
    await write;
    app.closePart('pause');
    ok(page.els.toasthost.innerHTML.includes('The pause: On.'), 'the message shows');
    // Focus: a stand-in opener for the message would show a wrong move.
    const focused = [];
    global.document.contains = () => true;
    global.document.querySelector = sel => ({ focus() { focused.push(sel); } });
    global.document.activeElement = { focus() { focused.push('the opener'); } };
    await act();
    eq(page.els.toasthost.innerHTML, '', 'the message is gone');
    eq(global.ui.open.includes('toast'), false, 'the message is no open part');
    eq(global.ui.open.length, global.ui.openers.length, 'each open part keeps its own opener');
    eq(bar(page), 'Not known', 'the bar');
    // Only the open Pause part takes the focus; with no part open, nothing does.
    eq(focused.filter(f => !/data-part="pause"/.test(f)), [], 'the focus');
    eq(focused.length > 0, global.ui.open.includes('pause'), 'the open part has the focus');
  });
}

test('another repository or source starts at Not known', async () => {
  for (const [kind, name] of [['server', 'contoso/other'], ['snapshot', 'contoso/target'], ['live', null]]) {
    const page = openPage(true);
    eq(bar(page), 'On', kind + ': before');
    global.ui.pauseTried = true;
    await app.showRepository(source(kind), LIST, name);
    eq(bar(page), 'Not known', kind + ': after');
    ok(page.els.foot.innerHTML.includes('Not known. Not read yet.'), kind + ': why, with no action of before');
  }
});

test('an answer never puts the pause on a source that is not Start-SfApp', async () => {
  const page = openPage(true);
  const write = choose('resume');
  await app.showRepository(source('snapshot'), LIST, 'contoso/other');
  page.writes[0].answer(OFF);
  await write;
  eq(bar(page), 'Not known', 'the bar of the snapshot file');
  ok(page.els.parts.innerHTML.includes('The pause: Off.'), 'the part still shows what Start-SfApp read back');
  ok(page.els.toasthost.innerHTML.includes('The pause: Off.'), 'the message agrees with the part');
});

test('the demo keeps its own pause: it changes at once, and a paint or a new choice does not lose it', async () => {
  const page = openPage(false, true);
  const write = choose('pause');
  eq(bar(page), 'Off', 'the page itself holds the demo pause, so it is never Not known');
  await write;
  eq(bar(page), 'On', 'after Pause');
  eq(page.writes, [], 'nothing is sent');
  app.closePart('pause');
  await app.showRepository(source('demo'), LIST, 'contoso/target');
  eq(bar(page), 'On', 'after the demo source is chosen again');
  await choose('resume');
  eq(bar(page), 'Off', 'after Remove the pause');
});

run('app pause state');
