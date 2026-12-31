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
 * - every page shows the notice in the demo, and no page shows it outside the
 *   demo;
 * - the pause in the demo changes only the page: the click handler of the
 *   page sends nothing, and the same click outside the demo sends one
 *   action to api/action;
 * - the repository picker of the demo offers only the demo source, and a
 *   source change in the demo reads nothing.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { lift, liftAll, liftConst, liftPage, modelOf: fullModel, test, eq, ok, run, REPO } = require('./_harness');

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
const modelOf = (entry, extra) => fullModel(app, entry, Object.assign({ sourceKind: 'demo', demo: true, paused: false }, extra));
/* One page as the browser shows it: the top bar, the bands, the list with its
 * foot, and what is selected. */
function pageHTML(place, sel, m) {
  const groups = app.groupsOf(place, m), first = sel || (groups.flatMap(g => g.rows)[0] || { id: null }).id;
  return app.bandsHTML(m) + app.navHTML(place, m.lists.actions.length) + app.toolsHTML(m) + app.listHTML(groups, first, 50) + app.footHTML(m) + app.detailHTML(place, first, m);
}
/* Each page with each of its rows: [place, sel]. */
const allPages = m => global.PLACES.flatMap(p => app.groupsOf(p.key, m).flatMap(g => g.rows).map(r => [p.key, r.id]));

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
  const of = stage => board.jobs.filter(v => v.stage === stage);
  for (const key of ['to-sort', 'ready', 'building', 'review', 'ci', 'merged', 'stopped', 'not-known']) { ok(of(key).length > 0, 'a job at ' + key); }
  const types = new Set(of('building').map(v => v.workType).filter(Boolean));
  ok(types.size >= 3, 'building jobs of 3 work types or more: ' + types.size);
  ok(board.jobs.some(app.waitsForYou), 'a job waits for you');
  ok(board.jobs.filter(v => v.open && v.round > 1).length >= 2, 'jobs in round 2 or 3');
  ok(board.jobs.some(v => v.ciResult === 'Failed' && v.open), 'an open job with a failed CI result');
  ok(app.problemsOf(board, entry).length >= 2, 'there are problems');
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

// ---- the notice on every page ---------------------------------------------------------

test('the notice is the one sentence of the demo, from the page table', () => {
  eq(global.DEMO.notice, NOTICE, 'the notice');
  eq(global.SOURCE_WORDS.demo, 'Demo, example data', 'the source name');
});

test('every page shows the notice in the demo, and no page shows it outside the demo', () => {
  let counted = 0;
  for (const details of [false, true]) {
    const m = modelOf(demoEntry(), { details }), real = modelOf(demoEntry(), { details, demo: false, sourceKind: 'snapshot', paused: null });
    for (const [place, sel] of allPages(m)) {
      const html = pageHTML(place, sel, m);
      ok(html.indexOf(NOTICE) >= 0 && html.indexOf(NOTICE) < 100, place + ' ' + sel + ': the notice is at the top');
      const old = pageHTML(place, sel, real);
      eq(old.includes(NOTICE) || /example (?:data|link)/i.test(old), false, place + ' ' + sel + ': no notice and no example words outside the demo');
      counted++;
    }
  }
  ok(counted > 60, 'pages checked: ' + counted);
});

test('the foot of the list names the demo as the source and says no GitHub read, and the top bar offers the pause', () => {
  const m = modelOf(demoEntry()), foot = app.footHTML(m);
  ok(foot.includes('Source: Demo, example data. Pause: Off.'), 'the source: ' + foot);
  ok(!/read of GitHub/.test(foot) && !foot.includes('Read again'), 'no GitHub read is claimed or offered');
  ok(app.toolsHTML(m).includes('data-open="pause"'), 'the Pause button');
  ok(!app.toolsHTML(modelOf(demoEntry(), { demo: false, sourceKind: 'snapshot' })).includes('data-open="pause"'), 'no Pause button on a snapshot file');
});

test('Connections in the demo says that the app read nothing from GitHub', () => {
  const rows = app.connectionsOf('demo', null, demoEntry(), Date.parse('2026-11-28T12:30:00Z'));
  eq(rows[0].name, 'Demo, example data', 'the source row');
  ok(!rows.some(r => /read of GitHub was|^Read at/.test(r.detail)), 'no row says that the app read GitHub');
  ok(rows.slice(1, 6).every(r => r.state === 'Example data'), 'each read is example data');
  const screen = app.detailHTML('settings', 'connections', modelOf(demoEntry()));
  ok(!/Read or written/.test(screen), 'the page Connections counts no read');
  eq(CLAIMS_GITHUB.filter(re => re.test(screen)).map(String), [], 'the page Connections claims no GitHub read');
  ok(screen.includes(global.DEMO.connectionsNote), 'the demo note of Connections');
  const real = app.connectionsOf('snapshot', null, demoEntry(), Date.parse('2026-11-28T12:30:00Z'));
  ok(/^The read of GitHub started at/.test(real[0].detail) && real[1].state === 'Read', 'outside the demo, the old rows');
  ok(app.detailHTML('settings', 'connections', modelOf(demoEntry(), { demo: false, sourceKind: 'snapshot' })).includes('Reload the page to read the file again.'), 'outside the demo, the old note');
});

/* Each sentence shape that says the app read GitHub, or that something
 * writes to it or acts there. SF-APP-DEMO-1 review: none may show in the
 * demo, on a page or in any part that opens. Each is planted below. */
const CLAIMS_GITHUB = [/read of GitHub started/i, /what GitHub said/i, /read again/i, /\bRead at \d/, /Start-SfApp writes/i, /Act on GitHub/i,
  /href="https:/i, /Open (?:it|the [a-z ]+) on GitHub<\/a>/i];

test('every claim shape finds its planted sentence', () => {
  const planted = ['The read of GitHub started at noon.', 'The app shows what GitHub said at the read time.', 'Reload the page to read again.', 'Read at 2026-11-28 12:00 UTC.',
    'Start-SfApp writes to GitHub.', 'Act on GitHub.', '<a href="https://github.com/contoso/x">', 'Open the job ticket on GitHub</a>'];
  eq(CLAIMS_GITHUB.map((re, i) => re.test(planted[i])), CLAIMS_GITHUB.map(() => true), 'each shape matches its plant');
});

/* Every part of the demo that a person can see: each row of the five pages,
 * with and without its details, each line of What happened open, each work
 * type open, the repository picker, the Pause part in each state, the search
 * results and the message at the bottom. */
function demoParts(demo) {
  const entry = demoEntry(), board = app.boardOf(entry), out = [];
  const model = extra => modelOf(entry, Object.assign({ demo, sourceKind: demo ? 'demo' : 'snapshot' }, extra));
  const add = (place, sel, extra, name) => out.push({ kind: 'page', name: place + ' ' + sel + (name || ''), html: pageHTML(place, sel, model(extra)) });
  for (const details of [false, true]) { for (const [place, sel] of allPages(model())) { add(place, sel, { details }, details ? ', details' : ''); } }
  for (const v of board.jobs) { for (const x of app.historyOf(v, entry, 0)) { add('jobs', String(v.issue), { event: app.eventKey(x) }, ', ' + x.title); } }
  for (const g of app.workTypeRows(entry, board).groups) { for (const r of g.rows) { add('settings', 'work-types', { type: r.key }, ', ' + r.key); } }
  const list = { result: 'ok', reason: null, repositories: ['contoso/example-app'] };
  out.push({ kind: 'dialog', name: 'picker', html: app.partHTML('picker', app.pickerBody({ sourceKind: 'demo', list, chosen: 'contoso/example-app', serverOffered: false, demo }), false, demo) });
  for (const p of [{ state: 'choose', answer: null }, { state: 'sending', answer: null }, { state: 'answer', answer: app.demoOwnerAction('pause', false) }]) {
    out.push({ kind: 'dialog', name: 'pause ' + p.state, html: app.partHTML('pause', app.pauseBody(p, demo, false), p.state !== 'choose', demo) });
  }
  out.push({ kind: 'search', name: 'search', html: app.searchHTML(app.searchJobs(board, 'the', entry), 'the', demo, false, app.searchFacts(board, entry, 'the'), model(), null, 50) });
  out.push({ kind: 'message', name: 'pause message', html: app.toastHTML(app.pauseToastText(true, demo)) });
  return out;
}

test('no page and no part that opens claims a GitHub read, a write or a real link in the demo', () => {
  const parts = demoParts(true);
  ok(parts.length > 150, 'parts checked: ' + parts.length);
  const found = [];
  for (const p of parts) { for (const re of CLAIMS_GITHUB) { if (re.test(p.html)) { found.push(p.name + ': ' + re); } } }
  eq(found, [], 'claims in the demo');
});

test('each dialog of the demo shows the notice: it covers the band of the page', () => {
  const parts = demoParts(true).filter(p => p.kind === 'dialog');
  eq(parts.length, 4, 'parts checked');
  eq(parts.filter(p => !p.html.includes(NOTICE)).map(p => p.name), [], 'parts with no notice');
  ok(app.pauseToastText(true, true).includes('demo'), 'the message names the demo');
});

test('the page paints the demo notice, and no claim and no link, through paint', () => {
  const els = setupPage();
  const list = { result: 'ok', reason: null, repositories: ['contoso/example-app'] };
  const cases = [
    ['a job', [], {}], ['the details of a job', ['details'], {}], ['the search', ['search'], { search: 'the' }], ['a work type', ['type'], { place: 'settings', type: 'claude-code-pc-builder' }],
    ['picker', ['picker'], { pending: { source: { kind: 'demo' }, list, chosen: 'contoso/example-app' } }], ['pause', ['pause'], { pause: { state: 'sending', answer: null } }],
  ];
  for (const [name, open, extra] of cases) {
    global.ui = Object.assign(liftConst(PAGE, 'ui'), { demo: true, source: { kind: 'demo' }, entry: demoEntry(), paused: false, open, openers: open.map(() => null) }, extra);
    global.ui.sel.jobs = '109';
    app.paint();
    ok(els.bands.innerHTML.includes(NOTICE), name + ': the notice');
    const html = Object.values(els).map(e => e.innerHTML).join('');
    eq(CLAIMS_GITHUB.filter(re => re.test(html)).map(String), [], name + ': no claim and no link');
    if (name === 'picker' || name === 'pause') { ok(els.parts.innerHTML.includes(NOTICE), name + ': the notice in the dialog'); }
  }
});

test('in the demo, links of the example data are words that say example link; outside, they are links', () => {
  const demoHtml = app.detailHTML('jobs', '109', modelOf(demoEntry(), { details: true }));
  ok(!/href="https:/.test(demoHtml), 'no link in the demo');
  ok(demoHtml.includes(global.DEMO.exampleLink), 'the words say example link');
  const real = app.detailHTML('jobs', '109', modelOf(demoEntry(), { details: true, demo: false, sourceKind: 'snapshot' }));
  ok(real.includes('href="https://github.com/contoso/example-app/issues/109"'), 'outside the demo, the link');
  const parts = demoParts(false);
  ok(parts.some(p => /href="https:/.test(p.html)), 'outside the demo, the pages have links');
  ok(parts.every(p => !p.html.includes(NOTICE)), 'outside the demo, no notice anywhere');
});

// ---- the pause in the demo --------------------------------------------------------------

/* The page's click handler, driven with a stand-in document: the test proves
 * what the handler does, not only what a helper would do. */
function setupPage() {
  const els = {};
  global.document = {
    getElementById: id => (els[id] || (els[id] = { id, innerHTML: '', value: '', className: '', focus() { } })),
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
  ok(els.foot.innerHTML.includes('Pause: On') && els.bands.innerHTML.includes('The factory is paused.'), 'the foot and the band follow at once');
  ok(els.bands.innerHTML.includes(NOTICE), 'the page painted again keeps the notice');
  global.ui.pause = { state: 'choose', answer: null };
  await app.onClick(clickOn('resume'));
  eq(fetched, [], 'fetches after resume');
  eq(global.ui.paused, false, 'the pause is off again');
  ok(els.foot.innerHTML.includes('Pause: Off') && !els.bands.innerHTML.includes('is paused'), 'the page shows the pause off');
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

test('the Pause part and the page Settings of the demo say that the pause changes only the page', () => {
  const body = app.pauseBody({ state: 'choose', answer: null }, true);
  ok(body.includes(global.DEMO.pauseChoose), 'the demo words');
  ok(!/Start-SfApp/.test(body), 'no word of Start-SfApp in the demo part');
  ok(app.pauseBody({ state: 'choose', answer: null }, false).includes('Start-SfApp adds the pause label'), 'outside the demo, the old words');
  const settings = app.detailHTML('settings', 'pause', modelOf(demoEntry()));
  ok(settings.includes('data-open="pause"') && settings.includes(global.DEMO.pauseChoose), 'the page Settings offers the demo pause');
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
