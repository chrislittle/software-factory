/* SF-APP-DEMO-1: the demo mode of the app (design section 11, The demo mode).
 *
 * What is proven here, each by running the app's own functions:
 * - the example data: src/app/demo/demo-snapshot.js holds the same data as
 *   src/app/demo/demo-snapshot.json, and it has a job at every stage the
 *   owner must see (sent back, waits for you, failed, merged, stopped, Not
 *   known), several work types, and closed jobs for History;
 * - the address: ?demo asks for the demo, and nothing else does;
 * - the demo source reads the example data from the script file, and the
 *   first source of a demo page makes no fetch at all, served by Start-SfApp
 *   or opened as a local file;
 * - the session with Start-SfApp keeps ?demo in the address when it removes
 *   the launch token, so a reload stays in the demo;
 * - every screen shows the notice in the demo, and no screen shows it outside
 *   the demo;
 * - the pause in the demo changes only the page: the click handler of the
 *   page sends nothing, and the same click outside the demo sends one
 *   action to api/action;
 * - the repository picker of the demo offers only the demo source, and a
 *   source change in the demo reads nothing.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { lift, liftAll, liftConst, liftPage, test, eq, ok, run, REPO } = require('./_harness');

const DATA = 'src/app/external/data.js';
const PAGE = 'src/app/index.html';
const DEMO_JSON = JSON.parse(fs.readFileSync(path.join(REPO, 'src/app/demo/demo-snapshot.json'), 'utf8'));
const DEMO_JS = fs.readFileSync(path.join(REPO, 'src/app/demo/demo-snapshot.js'), 'utf8');
const NOTICE = 'Demo: example data. Nothing here reads or writes GitHub.';

global.LIVE = liftConst(DATA, 'LIVE');
global.SERVER = liftConst(DATA, 'SERVER');
global.DEMO_DATA = liftConst(DATA, 'DEMO_DATA');
// SF-APP-FIRST-LOAD-1: every read of data.js ends at READ_LIMIT, and
// openFirstSource reads the kind that firstSourceKind gives.
global.READ_LIMIT = liftConst(DATA, 'READ_LIMIT');
const data = liftAll(DATA, ['withTimeLimit', 'readStopper', 'checkSnapshot', 'snapshotSource', 'failedSource', 'snapshotSourceFromText', 'openSnapshotSource',
  'servedByStartSfApp', 'launchTokenFrom', 'openServerSession', 'openServerSource', 'demoAsked', 'openDemoSource', 'firstSourceKind', 'openFirstSource']);

const lifted = liftPage(PAGE);
const app = lifted.app;
if (!lifted.consts.includes('DEMO')) { throw new Error('the page has no table DEMO'); }

/* The script file run as a browser runs it, with a stand-in window. */
function runDemoScript() {
  const win = {};
  // eslint-disable-next-line no-new-func
  new Function('window', DEMO_JS)(win);
  return win;
}

const at = (protocol, hostname, port, search, hash) => ({ protocol, hostname, port, search: search || '', hash: hash || '', pathname: '/index.html' });
const recorder = () => { const calls = []; const f = async (url, init) => { calls.push([url, init]); throw new Error('no fetch in this test'); }; f.calls = calls; return f; };

/* A document stand-in whose createElement('script') runs the demo script
 * on load, as a browser does. */
function fakeDoc(win, mode) {
  const added = [];
  return {
    added,
    head: {
      appendChild(el) {
        added.push(el.src);
        setImmediate(() => {
          if (mode === 'error') { el.onerror(); return; }
          if (mode !== 'empty') { Object.assign(win, runDemoScript()); }
          el.onload();
        });
      },
    },
    createElement(tag) { return { tag, src: '', onload: null, onerror: null }; },
  };
}

function demoEntry() { return JSON.parse(JSON.stringify(DEMO_JSON.repositories[0])); }
function modelOf(entry, extra) {
  const board = app.boardOf(entry);
  const lists = { known: board.known, actions: board.known ? app.actionsOf(board) : [], problems: app.problemsOf(board, entry),
    activity: board.known ? app.activityOf(entry) : [] };
  return Object.assign({
    entry, board, lists, sourceKind: 'demo', demo: true, list: null, now: Date.parse('2026-11-28T12:30:00Z'),
    filter: { workType: 'all', show: 'all', q: '' }, arrange: 'stage', tab: 'actions', wide: true,
    tables: { backlog: { tab: 'all', sort: 'issue', dir: -1, page: 0, per: 25, q: '' }, history: { sort: 'issue', dir: -1, page: 0, per: 25, q: '' } },
  }, extra || {});
}
function stationOf(stages, key) {
  for (const s of stages) { for (const st of s.stations) { if (st.key === key) { return st; } } }
  return null;
}

// ---- the example data ---------------------------------------------------------------

test('the script file holds exactly the data of the JSON file', () => {
  const win = runDemoScript();
  ok(win[global.DEMO_DATA.globalName], 'the script sets ' + global.DEMO_DATA.globalName);
  eq(win[global.DEMO_DATA.globalName], DEMO_JSON, 'the data');
});

test('the example data names one contoso repository, and the app reads it', () => {
  eq(DEMO_JSON.repositories.map(r => r.repository), ['contoso/example-app'], 'the repositories');
  eq(data.checkSnapshot(DEMO_JSON).ok, true, 'the source accepts it');
  const links = JSON.stringify(DEMO_JSON).match(/https:\/\/github\.com\/[^/"]+/g) || [];
  ok(links.length > 20, 'links found: ' + links.length);
  eq([...new Set(links)], ['https://github.com/contoso'], 'every link is a contoso link');
});

test('the example data has a job at every stage the owner must see, and several work types', () => {
  const entry = demoEntry();
  const board = app.boardOf(entry);
  const stages = app.liveStages(board, entry, { workType: 'all', show: 'all', q: '' });
  for (const key of ['to-sort', 'ready', 'review', 'ci', 'merged', 'stopped', 'not-known']) {
    ok(stationOf(stages, key) && stationOf(stages, key).jobs.length > 0, 'a job at ' + key);
  }
  const builders = stages.find(s => s.key === 'build').stations.filter(st => st.key.startsWith('building:') && st.jobs.length);
  ok(builders.length >= 3, 'building jobs of 3 work types or more: ' + builders.length);
  ok(stages.some(s => s.stations.some(st => st.you && st.jobs.length)), 'a job waits for you');
  ok(app.returnCounts(board).sentBack >= 2, 'jobs sent back: ' + app.returnCounts(board).sentBack);
  ok(board.jobs.some(v => v.ciResult === 'Failed' && v.open), 'an open job with a failed CI result');
  ok(app.problemsOf(board, entry).length >= 2, 'the Problems tab has rows');
  const results = app.historyRows(board).map(v => v.result);
  for (const r of ['Merged', 'Stopped', 'Closed']) { ok(results.includes(r), 'History has ' + r); }
  ok(app.workTypeRows(entry, board).known && app.settingsRows(entry).known, 'the registry and the settings file are there');
});

// ---- the address ------------------------------------------------------------------------

test('?demo asks for the demo, and nothing else does', () => {
  for (const s of ['?demo', '?demo=1', '?x=1&demo', '?demo&x=1']) { eq(data.demoAsked({ search: s }), true, s); }
  for (const s of ['', '?', '?demonstrate', '?x=demo', '?nodemo']) { eq(data.demoAsked({ search: s }), false, s || 'no query'); }
  eq(data.demoAsked({ search: '', hash: '#demo' }), false, 'a fragment is no query');
  eq(data.demoAsked(null), false, 'no location');
});

test('the page starts in the demo, with its pause off, only when the address asks for it', () => {
  global.demoAsked = data.demoAsked;
  eq(app.demoStateOf({ search: '?demo' }), { demo: true, paused: false }, 'the demo');
  eq(app.demoStateOf({ search: '' }), { demo: false, paused: null }, 'no demo: the pause is Not known');
});

// ---- the demo source --------------------------------------------------------------------

test('the demo source loads the example data from the script file, and reads it as the demo', async () => {
  const win = {};
  const doc = fakeDoc(win);
  const source = await data.openDemoSource(win, doc);
  eq(doc.added, ['demo/demo-snapshot.js'], 'the script it loads');
  eq(source.kind, 'demo', 'the kind');
  eq(await source.listRepositories(), { result: 'ok', reason: null, repositories: ['contoso/example-app'] }, 'the list');
  const read = await source.readRepository('contoso/example-app');
  eq(read.repository, DEMO_JSON.repositories[0], 'the entry');
  read.repository.jobs = [];
  eq((await source.readRepository('contoso/example-app')).repository.jobs.length, DEMO_JSON.repositories[0].jobs.length, 'each read is a copy');
});

test('the demo source is Not known when the script does not load or holds no data', async () => {
  for (const mode of ['error', 'empty']) {
    const win = {};
    const source = await data.openDemoSource(win, fakeDoc(win, mode));
    eq(source.kind, 'demo', mode + ': the kind');
    const list = await source.listRepositories();
    eq(list.result, 'not-known', mode + ': Not known');
    eq(list.repositories, [], mode + ': no repository');
    ok(/demo-snapshot\.js/.test(list.reason), mode + ': the reason names the file');
  }
});

test('a demo page makes no fetch at all for its first source, served or opened as a local file', async () => {
  const places = [
    ['Start-SfApp -Demo', at('http:', '127.0.0.1', '50123', '?demo'), { ok: true, token: 'a1'.repeat(32), reason: null }],
    ['a local file', at('file:', '', '', '?demo'), null],
    ['another host', at('https:', 'example.com', '', '?demo=1'), null],
  ];
  for (const [what, loc, session] of places) {
    const fetchImpl = recorder();
    const win = {};
    const source = await data.openFirstSource(loc, session, fetchImpl, win, fakeDoc(win));
    eq(fetchImpl.calls.length, 0, what + ': fetches');
    eq(source.kind, 'demo', what + ': the source');
  }
  // The same page with no ?demo reads as before: one fetch.
  const fetchImpl = recorder();
  const win = {};
  await data.openFirstSource(at('http:', '127.0.0.1', '50123', ''), { ok: true, token: 'a1'.repeat(32), reason: null }, fetchImpl, win, fakeDoc(win));
  eq(fetchImpl.calls.map(c => c[0]), ['api/snapshot'], 'no ?demo: the server source');
});

test('the session keeps ?demo in the address when it removes the launch token', async () => {
  const log = [];
  const hist = { replaceState(s, t, url) { log.push(url); } };
  const store = { getItem() { return null; }, setItem() { } };
  const post = async () => ({ ok: true, status: 200, text: async () => JSON.stringify({ schemaVersion: 1, session: 'a1'.repeat(32) }) });
  const loc = at('http:', '127.0.0.1', '50123', '?demo', '#launch=' + 'b2'.repeat(32));
  loc.pathname = '/';
  const s = await data.openServerSession(loc, hist, store, post);
  eq(s.ok, true, 'the session');
  eq(log, ['/?demo'], 'the address after the launch token is removed');
  const plain = at('http:', '127.0.0.1', '50123', '', '#launch=' + 'b2'.repeat(32));
  plain.pathname = '/';
  log.length = 0;
  await data.openServerSession(plain, hist, store, post);
  eq(log, ['/'], 'with no query, the path alone');
});

// ---- the notice on every screen ---------------------------------------------------------

test('the notice is the one sentence of the demo, from the page table', () => {
  eq(global.DEMO.notice, NOTICE, 'the notice');
  eq(global.SOURCE_WORDS.demo, 'Demo, example data', 'the source name');
});

test('every screen shows the notice in the demo, and no screen shows it outside the demo', () => {
  const keys = global.SCREENS.filter(s => s.key).map(s => s.key);
  eq(keys.length, 13, 'the screens');
  let counted = 0;
  for (const key of keys) {
    for (const wide of [true, false]) {
      const html = app.screenHTML(key, modelOf(demoEntry(), { wide, tab: wide ? 'actions' : 'flow' }));
      ok(html.includes(NOTICE), key + (wide ? ' (wide)' : ' (narrow)') + ' shows the notice');
      ok(html.indexOf(NOTICE) < 400, key + ': the notice is at the top of the screen');
      counted++;
      const real = app.screenHTML(key, modelOf(demoEntry(), { demo: false, sourceKind: 'snapshot', wide }));
      eq(real.includes(NOTICE) || /example data/i.test(real), false, key + ': no notice and no example data outside the demo');
    }
  }
  eq(counted, 26, 'screens checked');
});

test('the status bar names the demo as the source, says no GitHub read, and offers the pause', () => {
  const bar = app.barHTML({ repository: 'contoso/example-app', actions: 3, problems: 2, readAt: '2026-11-28T12:00:00Z', sourceKind: 'demo', inWork: '1.1.2',
    coordinator: 'Wrote in the last hour', notKnownReads: 0, paused: false });
  ok(bar.includes('Source: Demo, example data'), 'the source');
  ok(!/read of GitHub was/.test(bar), 'no GitHub read is claimed');
  ok(bar.includes('data-open="pause"'), 'the Pause button');
  const real = app.barHTML({ repository: 'contoso/example-app', actions: 3, problems: 2, readAt: '2026-11-28T12:00:00Z', sourceKind: 'snapshot', inWork: '1.1.2',
    coordinator: 'Wrote in the last hour', notKnownReads: 0, paused: null });
  ok(!real.includes('data-open="pause"'), 'no Pause button on a snapshot file');
});

test('Connections in the demo says that the app read nothing from GitHub', () => {
  const rows = app.connectionsOf('demo', null, demoEntry(), Date.parse('2026-11-28T12:30:00Z'));
  eq(rows[0].name, 'Demo, example data', 'the source row');
  ok(!rows.some(r => /read of GitHub was|^Read at/.test(r.detail)), 'no row says that the app read GitHub');
  ok(rows.slice(1, 6).every(r => r.state === 'Example data'), 'each read is example data');
  const screen = app.screenHTML('connections', modelOf(demoEntry()));
  ok(!/Read or written/.test(screen), 'the Connections screen counts no read');
  eq(CLAIMS_GITHUB.filter(re => re.test(screen)).map(String), [], 'the Connections screen claims no GitHub read');
  ok(screen.includes(global.DEMO.connectionsNote), 'the demo note of Connections');
  const real = app.connectionsOf('snapshot', null, demoEntry(), Date.parse('2026-11-28T12:30:00Z'));
  ok(/^The read of GitHub started at/.test(real[0].detail) && real[1].state === 'Read', 'outside the demo, the old rows');
  ok(app.screenHTML('connections', modelOf(demoEntry(), { demo: false, sourceKind: 'snapshot' })).includes('Reload the page to read the file again.'), 'outside the demo, the old note');
});

/* Each sentence shape that says the app read GitHub, or that something
 * writes to it or acts there. SF-APP-DEMO-1 review: none may show in the
 * demo, on a screen or in any part that opens. Each is planted below. */
const CLAIMS_GITHUB = [/read of GitHub started/i, /what GitHub said/i, /read again/i, /\bRead at \d/, /Start-SfApp writes/i, /Act on GitHub/i,
  /href="https:/i, /Open (?:it|the [a-z ]+) on GitHub<\/a>/i];

test('every claim shape finds its planted sentence', () => {
  const planted = ['The read of GitHub started at noon.', 'The app shows what GitHub said at the read time.', 'Reload the page to read again.', 'Read at 2026-11-28 12:00 UTC.',
    'Start-SfApp writes to GitHub.', 'Act on GitHub.', '<a href="https://github.com/contoso/x">', 'Open the job ticket on GitHub</a>'];
  eq(CLAIMS_GITHUB.map((re, i) => re.test(planted[i])), CLAIMS_GITHUB.map(() => true), 'each shape matches its plant');
});

/* Every part of the demo that a person can see: the 13 screens (wide and
 * narrow, each tab), the job panel of each job (each tab), the work-type
 * panel of each work type, the repository picker, the Pause part in each
 * state, the search results and the message at the bottom. */
function demoParts(demo) {
  const entry = demoEntry();
  const board = app.boardOf(entry);
  const out = [];
  for (const s of global.SCREENS.filter(x => x.key)) {
    for (const [wide, tab] of [[true, 'actions'], [true, 'problems'], [true, 'activity'], [false, 'flow'], [false, 'actions'], [false, 'problems'], [false, 'activity']]) {
      out.push({ kind: 'screen', name: s.key + ' ' + tab, html: app.screenHTML(s.key, modelOf(entry, { wide, tab, demo, sourceKind: demo ? 'demo' : 'snapshot' })) });
    }
  }
  for (const v of board.jobs) {
    for (const tab of ['overview', 'issue', 'file']) {
      out.push({ kind: 'panel', name: 'job ' + v.issue + ' ' + tab, html: app.drawerHTML('job', v.title, 'Job ticket #' + v.issue, app.jobDrawerBody(v, entry, tab, demo), app.stagePill(v), demo) });
    }
  }
  for (const g of app.workTypeRows(entry, board).groups) {
    for (const r of g.rows) { out.push({ kind: 'panel', name: 'type ' + r.key, html: app.drawerHTML('type', r.name, 'Work type', app.typeDrawerBody(r), null, demo) }); }
  }
  const list = { result: 'ok', reason: null, repositories: ['contoso/example-app'] };
  out.push({ kind: 'dialog', name: 'picker', html: app.partHTML('picker', app.pickerBody({ sourceKind: 'demo', list, chosen: 'contoso/example-app', serverOffered: false, demo }), false, demo) });
  for (const p of [{ state: 'choose', answer: null }, { state: 'sending', answer: null }, { state: 'answer', answer: app.demoOwnerAction('pause', false) }]) {
    out.push({ kind: 'dialog', name: 'pause ' + p.state, html: app.partHTML('pause', app.pauseBody(p, demo), p.state !== 'choose', demo) });
  }
  out.push({ kind: 'popover', name: 'search', html: app.searchHTML(app.searchJobs(board, 'the'), 'the', demo) });
  out.push({ kind: 'message', name: 'pause message', html: app.toastHTML(app.pauseToastText(true, demo)) });
  return out;
}

test('no screen and no part that opens claims a GitHub read, a write or a real link in the demo', () => {
  const parts = demoParts(true);
  ok(parts.length > 150, 'parts checked: ' + parts.length);
  const found = [];
  for (const p of parts) { for (const re of CLAIMS_GITHUB) { if (re.test(p.html)) { found.push(p.name + ': ' + re); } } }
  eq(found, [], 'claims in the demo');
});

test('every panel, dialog and popover of the demo shows the notice, at any width', () => {
  const parts = demoParts(true).filter(p => p.kind !== 'screen' && p.kind !== 'message');
  ok(parts.length > 40, 'parts checked: ' + parts.length);
  eq(parts.filter(p => !p.html.includes(NOTICE)).map(p => p.name), [], 'parts with no notice');
  // The panel holds the notice under its own header, so a narrow window,
  // where the panel covers the screen, still shows it.
  const job = parts.find(p => p.name === 'job 109 overview').html;
  ok(job.indexOf(NOTICE) > job.indexOf('<header>') && job.indexOf(NOTICE) < job.indexOf('class="scroll"'), 'the notice is under the panel header');
  ok(app.pauseToastText(true, true).includes('demo'), 'the message names the demo');
});

test('the page paints each part that opens with the demo notice and no link, through paintParts', () => {
  const els = setupPage();
  const list = { result: 'ok', reason: null, repositories: ['contoso/example-app'] };
  const cases = [
    ['job', { drawer: { issue: '109', tab: 'overview' } }],
    ['job', { drawer: { issue: '109', tab: 'issue' } }],
    ['type', { drawer: { key: 'claude-code-pc-builder' } }],
    ['picker', { pending: { source: { kind: 'demo' }, list, chosen: 'contoso/example-app' } }],
    ['pause', { pause: { state: 'sending', answer: null } }],
  ];
  for (const [id, extra] of cases) {
    Object.assign(global.ui, { demo: true, entry: demoEntry(), open: [id], openers: [null], search: '' }, extra);
    app.paintParts();
    const html = els.parts.innerHTML;
    ok(html.includes(NOTICE), id + ': the notice');
    eq(CLAIMS_GITHUB.filter(re => re.test(html)).map(String), [], id + ': no claim and no link');
  }
  Object.assign(global.ui, { demo: true, entry: demoEntry(), open: ['search'], openers: [null], search: 'the' });
  app.paintParts();
  ok(els.gres.innerHTML.includes(NOTICE), 'search: the notice');
});

test('in the demo, links of the example data are words that say example link; outside, they are links', () => {
  const v = app.boardOf(demoEntry()).jobs.find(j => j.issue === 109);
  const demoHtml = app.jobDrawerBody(v, demoEntry(), 'overview', true);
  ok(!/href="https:/.test(demoHtml), 'no link in the demo');
  ok(demoHtml.includes(global.DEMO.exampleLink), 'the words say example link');
  const real = app.jobDrawerBody(v, demoEntry(), 'overview', false);
  ok(real.includes('href="https://github.com/contoso/example-app/issues/109"'), 'outside the demo, the link');
  const parts = demoParts(false);
  ok(parts.some(p => /href="https:/.test(p.html)), 'outside the demo, the screens and panels have links');
  ok(parts.every(p => !p.html.includes(NOTICE)), 'outside the demo, no notice anywhere');
});

// ---- the pause in the demo --------------------------------------------------------------

/* The page's click handler, driven with a stand-in document: the test proves
 * what the handler does, not only what a helper would do. */
function setupPage() {
  const els = {};
  global.document = {
    // The return paths are drawn only on a real layout: no drawing here.
    getElementById: id => (id === 'returns' || id === 'flow' ? null : els[id] || (els[id] = { id, innerHTML: '', value: '', className: '', focus() { } })),
    querySelector: () => null, contains: () => false, activeElement: null, title: '',
  };
  global.window = { matchMedia: () => ({ matches: true }), location: { hash: '' }, history: { replaceState() { } } };
  global.setTimeout = () => 0;
  global.clearTimeout = () => { };
  global.sendOwnerAction = lift(DATA, 'sendOwnerAction');
  global.checkActionAnswer = lift(DATA, 'checkActionAnswer');
  return els;
}
const clickOn = action => ({ target: { closest: sel => (sel === '[data-action]' ? { getAttribute: () => action } : null) } });

test('the pause in the demo changes only the page, and sends nothing', async () => {
  const els = setupPage();
  const fetched = [];
  global.fetch = async (url, init) => { fetched.push(url); throw new Error('no fetch in the demo'); };
  Object.assign(global.ui, { demo: true, entry: demoEntry(), session: null, paused: false, pause: { state: 'choose', answer: null }, open: ['pause'], openers: [null] });
  await app.onClick(clickOn('pause'));
  eq(fetched, [], 'fetches');
  eq(global.ui.paused, true, 'the pause is on in the page');
  eq(global.ui.pause.answer.result, 'done', 'the answer');
  ok(global.ui.pause.answer.lines.join(' ').includes('Nothing went to GitHub'), 'the answer says nothing went to GitHub');
  ok(els.parts.innerHTML.includes('The pause: On'), 'the part shows the pause on');
  ok(els.topdyn.innerHTML.includes('Pause: On'), 'the status bar follows at once');
  ok(els.main.innerHTML.includes(NOTICE), 'the screen painted again keeps the notice');
  global.ui.pause = { state: 'choose', answer: null };
  await app.onClick(clickOn('resume'));
  eq(fetched, [], 'fetches after resume');
  eq(global.ui.paused, false, 'the pause is off again');
  ok(els.topdyn.innerHTML.includes('Pause: Off'), 'the status bar shows the pause off');
});

test('the same click outside the demo sends one action to api/action', async () => {
  setupPage();
  const fetched = [];
  global.fetch = async (url, init) => {
    fetched.push([url, init.method]);
    return { ok: true, status: 200, text: async () => JSON.stringify({ schemaVersion: 1, action: 'pause', result: 'done', paused: true, lines: ['Start-SfApp added the pause label.'] }) };
  };
  Object.assign(global.ui, { demo: false, entry: demoEntry(), session: { ok: true, token: 'a1'.repeat(32) }, source: { kind: 'server' }, paused: null, pause: { state: 'choose', answer: null }, open: ['pause'], openers: [null] });
  await app.onClick(clickOn('pause'));
  eq(fetched, [['api/action', 'POST']], 'one action');
  eq(global.ui.paused, true, 'the pause Start-SfApp read back');
});

test('the Pause part and the Settings screen of the demo say that the pause changes only the page', () => {
  const body = app.pauseBody({ state: 'choose', answer: null }, true);
  ok(body.includes(global.DEMO.pauseChoose), 'the demo words');
  ok(!/Start-SfApp/.test(body), 'no word of Start-SfApp in the demo part');
  ok(app.pauseBody({ state: 'choose', answer: null }, false).includes('Start-SfApp adds the pause label'), 'outside the demo, the old words');
  const settings = app.screenHTML('settings', modelOf(demoEntry()));
  ok(settings.includes('data-open="pause"') && settings.includes(global.DEMO.pauseChoose), 'the Settings screen offers the demo pause');
});

// ---- the repository picker of the demo --------------------------------------------------

test('the picker of the demo offers only the demo source, and a source change in the demo reads nothing', async () => {
  const list = { result: 'ok', reason: null, repositories: ['contoso/example-app'] };
  const html = app.pickerBody({ sourceKind: 'demo', list, chosen: 'contoso/example-app', serverOffered: true, demo: true });
  ok(html.includes('value="demo"'), 'the demo source');
  for (const other of ['value="server"', 'value="snapshot"', 'value="live"', 'data-snapshot-file']) { ok(!html.includes(other), 'no ' + other); }
  const real = app.pickerBody({ sourceKind: 'snapshot', list, chosen: null, serverOffered: false, demo: false });
  ok(real.includes('value="snapshot"') && real.includes('data-snapshot-file') && !real.includes('value="demo"'), 'outside the demo, the old sources');

  setupPage();
  const asked = [];
  global.openSnapshotSource = async (u) => { asked.push(u); return { kind: 'snapshot', listRepositories: async () => list }; };
  global.liveSource = () => { asked.push('live'); return { kind: 'live', listRepositories: async () => list }; };
  global.openServerSource = async () => { asked.push('server'); return { kind: 'server', listRepositories: async () => list }; };
  const demoSource = { kind: 'demo' };
  Object.assign(global.ui, { demo: true, pending: { source: demoSource, list, chosen: 'contoso/example-app', snapshot: demoSource } });
  for (const value of ['snapshot', 'live', 'server']) {
    await app.onChange({ target: { name: 'source', value, getAttribute: () => null, hasAttribute: () => false } });
  }
  eq(asked, [], 'reads in the demo');
  eq(global.ui.pending.source.kind, 'demo', 'the source stays the demo');
  Object.assign(global.ui, { demo: false, pending: { source: demoSource, list, chosen: null, snapshot: null } });
  await app.onChange({ target: { name: 'source', value: 'live', getAttribute: () => null, hasAttribute: () => false } });
  eq(asked, ['live'], 'outside the demo, a source change reads that source');
});

run('app-demo');
