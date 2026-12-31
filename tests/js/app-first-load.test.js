/* SF-APP-FIRST-LOAD-1: the page while its first read runs, and the time
 * limit of every read (design section 11, The first view).
 *
 * "Not known" means that a read failed or could not run (CLAUDE.md hard rule
 * 13). A read that still runs is not unknown. What is proven here, each by
 * running the app's own functions:
 * - the static first view of the page and the first view that start() paints
 *   say what the app reads: no "Not known", no pass and no fail;
 * - start() paints the first view BEFORE its first read, and keeps it while
 *   the read runs;
 * - when the read fails, start() paints Not known with the read that failed,
 *   as before; when start() itself stops with an error, the page says Not
 *   known, never the first view for ever;
 * - every read of data.js ends at its time limit with Not known and why, and
 *   stops the fetch; an answer in time is used, and the timer is cleared;
 * - the page waits longer than Start-SfApp's own limit of one request, so the
 *   server's own Not known answer comes first;
 * - the first view and the first read take the source from one function;
 * - the search says Not known, with why, for each read that failed, and what
 *   it found in the reads that worked (SF-APP-SEARCH-NOT-KNOWN-1).
 */
'use strict';
const fs = require('fs');
const path = require('path');
const nodeTimers = require('timers');
const { liftAll, liftConst, liftPage, test, testLimit, eq, ok, run, REPO } = require('./_harness');

testLimit(10);

const DATA = 'src/app/external/data.js';
const PAGE = 'src/app/index.html';
const SAMPLE_TEXT = fs.readFileSync(path.join(REPO, 'schemas/samples/app-snapshot.json'), 'utf8');

global.SERVER = liftConst(DATA, 'SERVER');
global.DEMO_DATA = liftConst(DATA, 'DEMO_DATA');
global.READ_LIMIT = liftConst(DATA, 'READ_LIMIT');
const DATA_NAMES = ['checkSnapshot', 'snapshotSource', 'failedSource', 'snapshotSourceFromText',
  'openSnapshotSource', 'openSnapshotFile', 'servedByStartSfApp', 'launchTokenFrom', 'browserStore', 'openServerSession', 'openServerSource',
  'demoAsked', 'openDemoSource', 'firstSourceKind', 'openFirstSource', 'withTimeLimit', 'readStopper'];
const data = liftAll(DATA, DATA_NAMES);

const lifted = liftPage(PAGE);
const app = lifted.app;
if (!lifted.functions.includes('firstViewHTML')) { throw new Error('the page has no function firstViewHTML'); }

const TOKEN = 'a1'.repeat(32);
const SESSION = { ok: true, token: TOKEN, reason: null };
const at = (protocol, hostname, port, search, hash) => ({ protocol, hostname, port, search: search || '', hash: hash || '', pathname: '/' });
const SERVED = () => at('http:', '127.0.0.1', '50123');
const FILE = () => at('https:', 'claude.ai', '');
const DEMO = () => at('http:', '127.0.0.1', '50123', '?demo');
const answer = (status, text) => ({ ok: status >= 200 && status < 300, status, text: async () => text });

/* The word of each sentence of the search that says nothing matches. The test
 * of the reads that worked proves that this finds the present sentence. */
const NO_MATCH = /\bmatch(es)?\b/;

/* Words and marks that say a read ended: Not known, a pass or a fail. The
 * first view must have none of them. */
const ENDED = [/Not known/i, /class="nk"/, /class="amber"/, /class="state/, /Passed|Failed|SHIP\b/];
function endedMarks(html) { return ENDED.filter(re => re.test(html)).map(String); }

/* A clock for data.js: the limit fires on the next turn of node, long before
 * a slow answer (30 ms) comes. Each call is recorded. */
function fastClock() {
  const clock = { set: [], cleared: [] };
  global.setTimeout = (fn, ms) => { const id = nodeTimers.setImmediate(fn); clock.set.push({ id, ms }); return id; };
  global.clearTimeout = (id) => { clock.cleared.push(id); nodeTimers.clearImmediate(id); };
  return clock;
}
/* A clock whose limit never fires. */
function stillClock() {
  const clock = { set: [], cleared: [] };
  let next = 1;
  global.setTimeout = (fn, ms) => { const id = next++; clock.set.push({ id, ms }); return id; };
  global.clearTimeout = (id) => { clock.cleared.push(id); };
  return clock;
}
/* A fetch that answers well, but only after 30 ms: after the fast limit. */
function slowFetch(text) {
  const calls = [];
  const f = (url, init) => { calls.push({ url, init }); return new Promise(resolve => nodeTimers.setTimeout(() => resolve(answer(200, text)), 30)); };
  f.calls = calls;
  return f;
}

// ---- the first view ---------------------------------------------------------------

test('the static first view of the page says what the page does, and no read ended', () => {
  const src = fs.readFileSync(path.join(REPO, PAGE), 'utf8');
  const m = src.match(/<section class="detail" id="detail"[^>]*>([\s\S]*?)<\/section>/);
  ok(m, 'the right side of the page');
  eq(endedMarks(m[1]), [], 'marks of a read that ended');
  ok(/class="readbox"/.test(m[1]), 'the box of a read that runs');
  ok(/The page starts/.test(m[1]), 'it says that the page starts');
});

test('the first view of each source says what the app reads, with no Not known, no pass and no fail', () => {
  const want = {
    server: [/Start-SfApp reads GitHub/, /can take up to 2 minutes/],
    snapshot: [/The app reads the file beside the page/],
    demo: [/The app reads the example data/],
  };
  for (const kind of Object.keys(want)) {
    const html = app.firstViewHTML(kind);
    eq(endedMarks(html), [], kind + ': marks of a read that ended');
    ok(/class="readbox"/.test(html) && /role="status"/.test(html), kind + ': the box of a read that runs, said to a screen reader');
    for (const re of want[kind]) { ok(re.test(html), kind + ': ' + re); }
  }
  ok(!/GitHub/.test(app.firstViewHTML('snapshot')), 'the view of a file does not say that the app reads GitHub');
  ok(!/Start-SfApp/.test(app.firstViewHTML('demo')), 'the demo view does not name Start-SfApp');
  eq(app.firstViewHTML('other'), app.firstViewHTML('snapshot'), 'a kind the page does not know: the snapshot file, the source openFirstSource reads then');
});

test('the first view and the first read take the source from one function', async () => {
  for (const [what, loc, kind] of [['served', SERVED(), 'server'], ['a file', FILE(), 'snapshot'], ['the demo', DEMO(), 'demo']]) {
    eq(data.firstSourceKind(loc), kind, what + ': the kind');
    const win = {};
    const doc = { head: { appendChild(el) { nodeTimers.setImmediate(() => el.onerror()); } }, createElement: () => ({}) };
    const src = await data.openFirstSource(loc, SESSION, async () => answer(200, SAMPLE_TEXT), win, doc);
    eq(src.kind, kind, what + ': the source openFirstSource reads');
  }
});

// ---- start(): the page in the browser ---------------------------------------------------

/* A page and a browser window, enough for start(). The listeners that start()
 * adds are kept in els.on (window) and els.doc (document), so a test can fire
 * them while the first read runs. */
function setupPage(loc) {
  const els = { on: {}, doc: {} };
  global.document = {
    getElementById: id => (els[id] || (els[id] = { id, innerHTML: '', value: '', className: '', focus() { } })),
    querySelector: () => null, contains: () => false, activeElement: null, title: '',
    addEventListener(name, fn) { (els.doc[name] = els.doc[name] || []).push(fn); }, head: { appendChild() { } }, createElement: () => ({}),
  };
  global.window = {
    location: loc, matchMedia: () => ({ matches: true }), history: { replaceState() { } },
    addEventListener(name, fn) { (els.on[name] = els.on[name] || []).push(fn); },
    sessionStorage: { getItem: () => TOKEN, setItem() { } },
  };
  Object.assign(global.ui, { open: [], openers: [], entry: null, readWhy: null, demo: false, session: null, repository: null,
    place: 'jobs', sel: { jobs: null, backlog: null, releases: null, history: null, settings: null }, search: '', reading: false });
  for (const name of DATA_NAMES) { global[name] = data[name]; }
  return els;
}

/* Fires every listener of one event that start() added. */
function fire(list, ev) { for (const fn of list || []) { fn(ev || {}); } }
const turns = async (n) => { for (let i = 0; i < (n || 5); i++) { await new Promise(r => nodeTimers.setImmediate(r)); } };

test('start() paints the first view before its first read, and keeps it while the read runs', async () => {
  stillClock();
  const els = setupPage(SERVED());
  let finish = null;
  global.openFirstSource = () => new Promise(resolve => { finish = resolve; });
  const started = app.start();
  await turns();
  ok(finish, 'the first read runs');
  eq(els.detail.innerHTML, app.firstViewHTML('server'), 'the first view of Start-SfApp while the read runs');
  finish(data.failedSource('Start-SfApp did not answer.', 'server'));
  await started;
  ok(/Not known/.test(els.detail.innerHTML), 'Not known after the read failed');
  ok(els.detail.innerHTML.includes('Start-SfApp did not answer.'), 'with the read that failed');
  ok(!els.detail.innerHTML.includes('Start-SfApp reads GitHub'), 'the first view is gone');
});

test('a new fragment or a search while the first read runs keeps the first view', async () => {
  stillClock();
  const els = setupPage(SERVED());
  let finish = null;
  global.openFirstSource = () => new Promise(resolve => { finish = resolve; });
  const started = app.start();
  await turns();
  ok(finish, 'the first read runs');
  ok((els.on.hashchange || []).length, 'start() added the hashchange listener');
  global.window.location.hash = '#history';
  fire(els.on.hashchange);
  eq(els.detail.innerHTML, app.firstViewHTML('server'), 'after a new fragment: the first view');
  eq(['foot', 'tools', 'bands', 'rows'].map(id => (els[id] ? els[id].innerHTML : '')), ['', '', '', ''], 'no list and no foot from empty state');
  eq(endedMarks(els.nav ? els.nav.innerHTML : ''), [], 'no count in the top bar from empty state');
  fire(els.doc.input, { target: { value: 'build', getAttribute: k => (k === 'data-i' ? 'gq' : null) } });
  ok(els.rows.innerHTML.includes(global.SEARCH_WORDS.reading), 'the search says that the app reads');
  ok(!NO_MATCH.test(els.rows.innerHTML), 'the search does not say that nothing matches');
  // The read ends: the page paints what it read, on the page of the fragment.
  global.ui.open = []; global.ui.openers = []; global.ui.search = '';
  const doc = JSON.parse(SAMPLE_TEXT);
  doc.repositories = [doc.repositories[0]];
  finish(data.snapshotSource(doc, 'server'));
  await started;
  ok(!els.detail.innerHTML.includes('class="readbox"'), 'the first view is gone after the read');
  eq(global.ui.place, 'history', 'the page of the new fragment');
});

test('start() paints the first view before the session, the first read of Start-SfApp', async () => {
  stillClock();
  const els = setupPage(at('http:', '127.0.0.1', '50123', '', '#launch=' + 'b2'.repeat(32)));
  let session = null;
  global.openServerSession = () => new Promise(resolve => { session = resolve; });
  const started = app.start();
  await turns();
  ok(session, 'the session read runs');
  eq(els.detail.innerHTML, app.firstViewHTML('server'), 'the first view while the session read runs');
  session({ ok: false, token: null, reason: global.SERVER.launchRefused });
  await started;
  ok(/Not known/.test(els.detail.innerHTML) && els.detail.innerHTML.includes('Start-SfApp refused the address.'), 'Not known with the refused session');
});

test('when start() stops with an error, the page says Not known, not the first view for ever', async () => {
  stillClock();
  const els = setupPage(SERVED());
  global.openFirstSource = async () => { throw new Error('a defect in the page'); };
  const errors = [];
  const keep = console.error;
  console.error = (...a) => { errors.push(a); };
  try {
    await app.startPage();
  } finally {
    console.error = keep;
  }
  ok(/Not known/.test(els.detail.innerHTML), 'Not known');
  ok(els.detail.innerHTML.includes(global.FIRST_VIEW.stopped), 'with why');
  ok(!els.detail.innerHTML.includes('Start-SfApp reads GitHub'), 'the first view is gone');
  eq(errors.length, 1, 'the error goes to the browser console');
});

test('a first read of the repository that stops with an error says so, and the error is not hidden', async () => {
  stillClock();
  const els = setupPage(SERVED());
  global.openFirstSource = async () => ({ kind: 'server', listRepositories: async () => ({ result: 'ok', reason: null, repositories: ['contoso/target'] }), readRepository: async () => { throw new Error('planted'); } });
  const errors = [], keep = console.error;
  console.error = (...a) => { errors.push(a); };
  try { await app.startPage(); } finally { console.error = keep; }
  ok(els.detail.innerHTML.includes(global.FIRST_VIEW.stopped), 'Not known, with why');
  eq(errors.length, 1, 'the error goes to the browser console');
});

test('start() takes the look that the browser keeps, so Settings shows the choice of an earlier start', async () => {
  for (const [cookie, look] of [['sf-theme=light', 'light'], ['', 'dark']]) {
    stillClock();
    setupPage(SERVED());
    global.document.cookie = cookie;
    global.ui.theme = 'pc';
    global.openFirstSource = async () => data.failedSource('no read', 'server');
    await app.start();
    eq(global.ui.theme, look, 'the look of the cookie "' + cookie + '"');
  }
});

test('an error after start() painted what it read keeps that page', async () => {
  stillClock();
  const els = setupPage(FILE());
  // A file with two repositories: start() paints, then opens the picker, and
  // the picker's focus step throws.
  global.fetch = async () => answer(200, SAMPLE_TEXT);
  global.document.querySelector = () => { throw new Error('a defect in the picker'); };
  const keep = console.error;
  console.error = () => { };
  try {
    await app.startPage();
  } finally {
    console.error = keep;
  }
  ok(els.detail.innerHTML.length > 0, 'a painted page');
  ok(!els.detail.innerHTML.includes(global.FIRST_VIEW.stopped), 'not the words of a page that stopped before its read');
  ok(!els.detail.innerHTML.includes('class="readbox"'), 'not the first view');
});

test('a first read that works shows the jobs', async () => {
  stillClock();
  const els = setupPage(SERVED());
  global.fetch = async () => answer(200, JSON.stringify(Object.assign(JSON.parse(SAMPLE_TEXT), { repositories: [JSON.parse(SAMPLE_TEXT).repositories[0]] })));
  await app.start();
  ok(els.rows.innerHTML.includes('Your actions') && els.rows.innerHTML.includes('data-v="42"'), 'the list with its jobs');
  ok(els.detail.innerHTML.includes('<span>Job 44</span>'), 'and the first one is open');
  ok(!els.detail.innerHTML.includes('Start-SfApp reads GitHub'), 'the first view is gone');
  eq(global.ui.repository, 'contoso/target', 'the repository');
});

// ---- the search after the first read (SF-APP-SEARCH-NOT-KNOWN-1) ----------------------------

/* Starts the page over one repository entry, types q in Find a job and gives what the search shows: html, and text with no tags. */
async function searchFor(entry, q) {
  stillClock();
  const els = setupPage(SERVED());
  global.fetch = async () => (entry ? answer(200, JSON.stringify({ schemaVersion: 1, repositories: [entry] })) : answer(502, ''));
  await app.start();
  return typed(els, q);
}
function typed(els, q) {
  fire(els.doc.input, { target: { value: q, getAttribute: k => (k === 'data-i' ? 'gq' : null) } });
  const html = els.rows.innerHTML;
  return { html, text: html.replace(/<[^>]*>/g, ' ').replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/\s+/g, ' '), rows: (html.match(/data-a="pick"/g) || []).length };
}
const ISSUES_WHY = 'GitHub refused the read: HTTP 403.';
const PULLS_WHY = 'GitHub refused the read: HTTP 502.';
/* The sample's first repository, with the reads that the test names failed.
 * Each job has a status comment that was read, unless the test says so. */
function searched(failed) {
  const e = JSON.parse(SAMPLE_TEXT).repositories[0];
  const read = e.jobs.filter(j => j.status.result === 'ok');
  ok(read.length > 1 && read.length < e.jobs.length, 'the sample has jobs with and without a status that was read');
  if (!failed.includes('items')) { e.jobs = read; }
  if (failed.includes('issues')) { e.jobs = null; e.reads.issues = { result: 'failed', readAt: e.readAt, reason: ISSUES_WHY }; }
  if (failed.includes('pulls')) { e.pullRequests = null; e.reads.pullRequests = { result: 'failed', readAt: e.readAt, reason: PULLS_WHY }; }
  return e;
}

test('the search after a read that failed as a whole says Not known with why, never that nothing matches', async () => {
  const got = await searchFor(null, 'build');
  ok(got.text.includes('Job tickets and pull requests: Not known'), 'Not known: ' + got.text);
  ok(got.text.includes('The answer was HTTP 502.'), 'with why');
  ok(!NO_MATCH.test(got.text), 'it does not say that nothing matches');
  ok(!/Results?\b/.test(got.text), 'no count');
  ok(/data-close="search"[^>]*>Close</.test(got.html), 'the way back');
});

test('the search after the read of the job tickets failed shows the pull requests that match, and says Job tickets: Not known', async () => {
  const got = await searchFor(searched(['issues']), '#52');
  ok(got.text.includes('Job tickets: Not known'), 'Not known');
  ok(got.text.includes(ISSUES_WHY), 'with why');
  ok(!got.text.includes('ull requests: Not known'), 'the pull requests were read');
  ok(got.text.includes('Pull request 52') && got.html.includes('href="https://github.com/contoso/target/pull/52"'), 'the pull request that was found, with its link');
  ok(!got.text.includes('Pull request 50') && !got.text.includes('Pull request 51'), 'no other pull request');
  eq(got.rows, 0, 'no job row');
  const none = await searchFor(searched(['issues']), 'summary');
  ok(none.text.includes('Job tickets: Not known') && none.text.includes(ISSUES_WHY), 'no pull request found: still Not known with why');
  ok(!/No job ticket/.test(none.text), 'it says nothing about a job ticket');
  ok(none.text.includes('No pull request whose text says "Closes #&lt;issue&gt;" has "summary" in its number.'), 'what the search looked at: ' + none.text);
});

test('the search after the read of the pull requests failed shows the job tickets, and says Pull requests: Not known', async () => {
  const got = await searchFor(searched(['pulls']), 'summary');
  eq(got.rows, 1, 'the job ticket that matches');
  ok(got.text.includes('Result 1'), 'the count of what was found');
  ok(got.text.includes('Pull requests: Not known') && got.text.includes(PULLS_WHY), 'and what is not known, with why');
  const none = await searchFor(searched(['pulls']), '#52');
  ok(none.text.includes('Pull requests: Not known') && none.text.includes(PULLS_WHY), 'no job found: Not known with why');
  ok(none.text.includes('No job ticket matches "#52".'), 'the job tickets were read');
  ok(!/no pull request/i.test(none.text), 'it says nothing about a pull request');
});

test('the search after both reads failed says Not known for both, each with its own why', async () => {
  const got = await searchFor(searched(['issues', 'pulls']), '#52');
  ok(got.text.includes('Job tickets: Not known') && got.text.includes(ISSUES_WHY), 'the job tickets');
  ok(got.text.includes('Pull requests: Not known') && got.text.includes(PULLS_WHY), 'the pull requests');
  ok(!NO_MATCH.test(got.text) && !/No pull request|Result/.test(got.text), 'no answer from no data');
});

test('the search counts the job tickets whose item is Not known', async () => {
  const entry = searched(['items']);
  const unread = entry.jobs.filter(j => j.status.result !== 'ok').length;
  const got = await searchFor(entry, 'SF-NO-SUCH-1');
  ok(got.text.includes('The item of ' + unread + ' job tickets is Not known.'), 'the count: ' + got.text);
  ok((await searchFor(entry, 'summary')).text.includes('The item of ' + unread + ' job tickets is Not known.'), 'with a result too');
  entry.jobs = entry.jobs.filter(j => j.status.result === 'ok').concat(entry.jobs.filter(j => j.status.result === 'not-known').slice(0, 1));
  ok((await searchFor(entry, 'SF-NO-SUCH-1')).text.includes('The item of 1 job ticket is Not known.'), 'one job ticket');
});

test('the search after reads that worked says that nothing matches, or what matches, and no Not known', async () => {
  const none = await searchFor(searched([]), 'zzz');
  ok(none.text.includes('No job ticket, and no pull request of a job ticket, matches "zzz".'), 'nothing matches: ' + none.text);
  ok(NO_MATCH.test(none.text), 'NO_MATCH finds the sentence that the page prints now');
  ok(!/Not known/.test(none.text), 'nothing is unknown');
  const got = await searchFor(searched([]), '#52');
  eq(got.rows, 1, 'the job of the pull request');
  ok(got.text.includes('Result 1') && !/Not known|Pull request 52/.test(got.text), 'one row, the job');
  const empty = searched([]);
  empty.pullRequests = [];
  ok(!/Not known/.test((await searchFor(empty, 'zzz')).text), 'an empty list that was read is an answer');
});

test('the search shows each pull request as text, and no link in the demo', () => {
  const entry = searched(['issues']);
  entry.pullRequests = Array.from({ length: 9 }, (_, i) => Object.assign({}, entry.pullRequests[0], { number: 60 + i, title: '<img src=x>' }));
  const facts = app.searchFacts(app.boardOf(entry), entry, '#6');
  // No limit of 8 now (SF-APP-DESIGN-A-1): the answer takes the place of the
  // list, which scrolls. The old box over the page had no room for more.
  eq(facts.pulls.length, 9, 'each one that matches');
  const html = app.searchHTML([], '#6', false, false, facts);
  ok(!html.includes('<img') && html.includes('&lt;img'), 'the title is text');
  const demo = app.searchHTML([], '#6', true, false, facts);
  ok(!demo.includes('<a ') && demo.includes(global.DEMO.exampleLink), 'the demo shows no link');
});

test('the search after the page stopped with an error says Not known, not that the app reads', async () => {
  stillClock();
  const els = setupPage(SERVED());
  let fail = null;
  global.openFirstSource = () => new Promise((resolve, reject) => { fail = reject; });
  const keep = console.error;
  console.error = () => { };
  try {
    const started = app.startPage();
    await turns();
    ok(typed(els, 'build').text.includes(global.SEARCH_WORDS.reading), 'the read runs');
    fail(new Error('a defect'));
    await started;
  } finally {
    console.error = keep;
  }
  const open = els.rows.innerHTML;
  ok(open.includes(global.FIRST_VIEW.stopped) && !open.includes(global.SEARCH_WORDS.reading), 'the open search changes at once');
  const got = typed(els, 'builder');
  ok(got.text.includes('Not known') && got.text.includes(global.FIRST_VIEW.stopped), 'Not known with why');
  ok(!NO_MATCH.test(got.text), 'it does not say that nothing matches');
});

test('a first read of Start-SfApp that failed opens no picker, and the page reads again (SF-APP-ONE-JOB-1)', async () => {
  stillClock();
  const els = setupPage(SERVED());
  global.fetch = async () => answer(502, 'Bad gateway');
  await app.start();
  eq(global.ui.open, [], 'the picker would stop the next read');
  ok(global.ui.fresh.dueAt > 0 && global.ui.fresh.fails === 1, 'the next read has its time');
  ok(els.foot.innerHTML.includes('The page reads again by itself.'), 'the foot says so');
});

// ---- the page that Start-SfApp did not open (SF-APP-DESIGN-A-1) ----------------------------

const plain = html => html.replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim();
const fileWith = n => { const doc = JSON.parse(SAMPLE_TEXT); doc.repositories = doc.repositories.slice(0, n); return JSON.stringify(doc); };
async function openedPage(get, hash) {
  stillClock();
  const els = setupPage(at('https:', 'claude.ai', '', '', hash));
  global.fetch = get;
  await app.start();
  return els;
}

test('with no file, the page says one sentence and has one button; with a file that is wrong, it also says why', async () => {
  for (const [what, get, why] of [
    ['no file', async () => answer(404, ''), ''], ['a page that opens as a local file', async () => { throw new Error('refused'); }, ''],
    ['a file that is wrong', async () => answer(200, '{ not json'), ' The file is not valid JSON.'],
    ['an answer that is an error', async () => answer(500, ''), ' The app could not read the file. The answer was HTTP 500.'],
    ['a file with no repository', async () => answer(200, fileWith(0)), ' The file holds no repository.'],
  ]) {
    const els = await openedPage(get);
    eq(plain(els.detail.innerHTML), 'Start the app with Start-SfApp.' + why + ' Open a snapshot file', what);
    eq((els.detail.innerHTML.match(/data-snapshot-file/g) || []).length, 1, what + ': one button');
    eq([els.rows.innerHTML, els.foot.innerHTML, els.tools.innerHTML, els.find.hidden, els.work.className, global.ui.open], ['', '', '', true, 'work open alone', []], what + ': nothing beside it, and no dialog');
  }
  // Appearance needs no data.
  const els = await openedPage(async () => answer(404, ''), '#settings/appearance');
  ok(els.detail.innerHTML.includes('<h1>Appearance</h1>') && !els.detail.innerHTML.includes('data-snapshot-file'), 'Settings');
});

test('a file with one repository opens; with two, the page offers only their names, with Cancel', async () => {
  let els = await openedPage(async () => answer(200, fileWith(1)));
  ok(els.tools.innerHTML.startsWith('<p class="repo"><span>contoso/target</span></p>') && els.rows.innerHTML.includes('Your actions'), 'one: its name is text, and its jobs show');
  els = await openedPage(async () => answer(200, fileWith(2)));
  eq(global.ui.open, ['picker'], 'two: the names');
  const dialog = els.parts.innerHTML;
  eq([...dialog.matchAll(/value="([^"]+)"/g)].map(m => m[1]), ['contoso/target', 'contoso/second-target'], 'the names');
  ok(/>Cancel</.test(dialog) && !/snapshot|Source|GitHub/.test(plain(dialog)), 'and nothing about where they come from: ' + plain(dialog));
  await app.onChange({ target: { name: 'repo', value: 'contoso/second-target', getAttribute: () => null, hasAttribute: () => false } });
  eq(global.ui.pending.chosen, 'contoso/second-target', 'the choice, not saved yet');
  eq(app.keyAction(global.ui.open, 'Escape'), 'picker', 'Escape does the same as Cancel');
  app.closePart('picker');
  eq([global.ui.open, global.ui.pending, global.ui.repository], [[], null, null], 'Cancel changes nothing');
  ok(/<button[^>]*data-open="picker"[^>]*><span>Choose a repository</.test(els.tools.innerHTML), 'the header still offers the names');
});

test('the file that the owner opens shows, and a wrong one says why and lets the owner open another', async () => {
  const els = await openedPage(async () => answer(404, ''));
  const open = text => app.onChange({ target: { getAttribute: () => null, hasAttribute: k => k === 'data-snapshot-file', files: [{ text: async () => text }] } });
  await open('[]');
  ok(plain(els.detail.innerHTML).startsWith('Start the app with Start-SfApp. The file ') && els.detail.innerHTML.includes('data-snapshot-file'), plain(els.detail.innerHTML));
  await open(fileWith(1));
  eq(global.ui.repository, 'contoso/target', 'the repository of the file');
  ok(els.rows.innerHTML.includes('Your actions') && !els.detail.innerHTML.includes('data-snapshot-file'), 'its jobs');
  await open(fileWith(2));
  eq(global.ui.repository, 'contoso/target', 'a page with data takes no other file');
});

test('of two files that the owner opens, the one that was read first shows', async () => {
  await openedPage(async () => answer(404, ''));
  const ends = [], slow = () => ({ text: () => new Promise(r => { ends.push(r); }) });
  const one = app.openFile(slow()), two = app.openFile(slow());
  ends[1](fileWith(1)); await two;
  const second = JSON.parse(SAMPLE_TEXT); second.repositories = [second.repositories[1]];
  ends[0](JSON.stringify(second)); await one;
  eq(global.ui.repository, 'contoso/target', 'the late file changes nothing');
});

test('Repository says why the pull requests are Not known when their read failed', async () => {
  stillClock();
  const els = setupPage(at('http:', '127.0.0.1', '50123', '', '#settings/repository'));
  global.fetch = async () => answer(200, JSON.stringify({ schemaVersion: 1, repositories: [searched(['pulls'])] }));
  await app.start();
  ok(els.detail.innerHTML.includes(PULLS_WHY), 'with why');
  ok(!els.detail.innerHTML.includes('No pull request of a job ticket is open.'), 'no answer from no data');
});

test('the merge time and the pull request of an ended job are Not known, never None, when the read of the pull requests failed', async () => {
  const shown = async failed => {
    const entry = searched(failed);
    stillClock();
    const els = setupPage(at('http:', '127.0.0.1', '50123', '', '#history/43'));
    global.fetch = async () => answer(200, JSON.stringify({ schemaVersion: 1, repositories: [entry] }));
    await app.start();
    app.openPart('details');
    return { list: els.rows.innerHTML.replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' '), job: els.detail.innerHTML };
  };
  const lost = await shown(['pulls']);
  ok(lost.list.includes('Merged, time Not known 1'), 'the list: ' + lost.list);
  ok(lost.job.includes('Pull request: Not known') && !lost.job.includes('No pull request comes'), 'the job view');
  const read = await shown([]);
  ok(!read.list.includes('time Not known') && read.job.includes('Pull request 51'), 'a read that worked');
});

// ---- the time limit of every read in data.js -------------------------------------------

test('the page waits longer than Start-SfApp waits for one request, so the server answers first', () => {
  const ps = fs.readFileSync(path.join(REPO, 'src/SoftwareFactory/Private/app/AppServer.ps1'), 'utf8');
  const m = ps.match(/function Get-SfAppRequestDeadline[\s\S]*?\[int\]\$Seconds = (\d+)\)/);
  ok(m, 'the time limit of one request in Start-SfApp');
  const server = Number(m[1]) * 1000;
  ok(global.READ_LIMIT.ms > server, 'the page limit ' + global.READ_LIMIT.ms + ' ms is longer than ' + server + ' ms');
  ok(global.READ_LIMIT.ms <= server + 15000, 'and at most 15 seconds longer');
  const seconds = String(global.READ_LIMIT.ms / 1000) + ' seconds';
  ok(global.READ_LIMIT.server.includes(seconds) && global.READ_LIMIT.file.includes(seconds), 'the words say the limit: ' + seconds);
});

test('a server read past the limit is Not known with why, and the fetch is stopped', async () => {
  const clock = fastClock();
  const get = slowFetch(SAMPLE_TEXT);
  const src = await data.openServerSource(SESSION, get);
  eq(await src.listRepositories(), { result: 'not-known', reason: global.READ_LIMIT.server, repositories: [] }, 'Not known');
  eq(src.kind, 'server', 'the kind');
  eq(get.calls[0].init.signal.aborted, true, 'the fetch is stopped');
  eq(clock.set.map(s => s.ms), [global.READ_LIMIT.ms], 'the limit');
});

test('a snapshot file read past the limit is Not known with why, and the fetch is stopped', async () => {
  fastClock();
  const get = slowFetch(SAMPLE_TEXT);
  const src = await data.openSnapshotSource('snapshot.json', get);
  eq(await src.listRepositories(), { result: 'not-known', reason: global.READ_LIMIT.file, repositories: [] }, 'Not known');
  eq(get.calls[0].init.signal.aborted, true, 'the fetch is stopped');
});

test('a session read past the limit is no session, with why', async () => {
  fastClock();
  const post = slowFetch(JSON.stringify({ schemaVersion: 1, session: TOKEN }));
  const store = { items: {}, getItem() { return null; }, setItem(k, v) { this.items[k] = v; } };
  const got = await data.openServerSession(at('http:', '127.0.0.1', '50123', '', '#launch=' + 'b2'.repeat(32)), { replaceState() { } }, store, post);
  eq(got, { ok: false, token: null, reason: global.READ_LIMIT.server }, 'no session');
  eq(post.calls[0].init.signal.aborted, true, 'the fetch is stopped');
  await new Promise(r => nodeTimers.setTimeout(r, 60));
  eq(store.items, {}, 'a late answer keeps no session token');
});

test('a demo script that loads only after the limit is Not known', async () => {
  fastClock();
  const win = {};
  // The script loads, with good data, 30 ms later: after the fast limit.
  const doc = { head: { appendChild(el) { nodeTimers.setTimeout(() => { win[global.DEMO_DATA.globalName] = JSON.parse(SAMPLE_TEXT); el.onload(); }, 30); } }, createElement: () => ({}) };
  const src = await data.openDemoSource(win, doc);
  eq((await src.listRepositories()).reason, global.DEMO_DATA.notLoaded, 'Not known');
});

test('a read in time is used, and its timer is cleared', async () => {
  const clock = stillClock();
  const src = await data.openServerSource(SESSION, async () => answer(200, SAMPLE_TEXT));
  eq((await src.listRepositories()).result, 'ok', 'the server read');
  const file = await data.openSnapshotSource('snapshot.json', async () => answer(200, SAMPLE_TEXT));
  eq((await file.listRepositories()).result, 'ok', 'the file read');
  eq(clock.set.length, 2, 'two limits');
  eq(clock.cleared, clock.set.map(s => s.id), 'each limit cleared');
});

test('withTimeLimit stops nothing when the read ends first, and stops the read at the limit', async () => {
  stillClock();
  const stop = { aborted: 0, abort() { this.aborted++; } };
  eq(await data.withTimeLimit(Promise.resolve('read'), () => 'late', stop), 'read', 'in time');
  eq(stop.aborted, 0, 'not stopped');
  fastClock();
  eq(await data.withTimeLimit(new Promise(() => { }), () => 'late', stop), 'late', 'at the limit');
  eq(stop.aborted, 1, 'stopped once');
  eq(await data.withTimeLimit(new Promise(() => { }), () => 'late', null), 'late', 'with no AbortController');
});

// Last: with the limit removed, this read never ends, and node stops the
// file here. The tests above have then failed by their own checks already.
test('a read that never ends: the page shows Not known with the time limit, through the real data.js', async () => {
  const clock = fastClock();
  const els = setupPage(SERVED());
  const fetches = [];
  global.fetch = (url, init) => { fetches.push({ url, init }); return new Promise(() => { }); };
  await app.start();
  eq(fetches.map(f => f.url), ['api/snapshot'], 'the one read');
  eq(fetches[0].init.signal.aborted, true, 'the fetch is stopped at the limit');
  eq(clock.set.map(s => s.ms), [global.READ_LIMIT.ms], 'one time limit');
  ok(/Not known/.test(els.detail.innerHTML), 'Not known');
  ok(els.detail.innerHTML.includes(global.READ_LIMIT.server), 'with the time limit');
});

run('app-first-load');
