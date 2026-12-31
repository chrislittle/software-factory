/* SF-APP-LOCAL-1: the page that Start-SfApp serves (design section 11, The
 * local server).
 *
 * - The page knows Start-SfApp serves it when it is on http://127.0.0.1:<port>.
 *   Then it reads api/snapshot (the server source); anywhere else it reads the
 *   snapshot file, as before.
 * - The session: the page takes the one-time launch token from the address
 *   fragment, removes it from the address bar and the history first, trades
 *   it once at api/session, and keeps the session token in sessionStorage. It
 *   sends the token in the header X-Sf-Session on every api/ request. No
 *   token is in a cookie.
 * - A failed read is Not known with why, never an empty list (hard rule 13).
 * - The owner action is a POST of one app-action document; an answer that is
 *   not in the app-action-answer shape is Not known, never done. A refusal of
 *   the request before any write says that nothing was written.
 * - The page shows the source it reads, and the Pause part only when
 *   Start-SfApp serves it. The Pause part says Cancel while it holds a choice,
 *   and Close when it only shows the answer (hard rule 10). A second click
 *   while a write runs sends nothing.
 *
 * Every function here is lifted out of the app's own files and run.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { lift, liftAll, liftConst, liftPage, modelOf, test, eq, ok, run, REPO } = require('./_harness');

const DATA = 'src/app/external/data.js';
const PAGE = 'src/app/index.html';
const SAMPLE_TEXT = fs.readFileSync(path.join(REPO, 'schemas/samples/app-snapshot.json'), 'utf8');
const ANSWER_DONE = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-action-answer.json'), 'utf8'));
const ANSWER_REFUSED = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-action-answer.refused.json'), 'utf8'));
const SESSION_DOC = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-session.json'), 'utf8'));
const ACTION_SCHEMA = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/app-action.schema.json'), 'utf8'));
const ANSWER_SCHEMA = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/app-action-answer.schema.json'), 'utf8'));

global.SERVER = liftConst(DATA, 'SERVER');
global.DEMO_DATA = liftConst(DATA, 'DEMO_DATA');
// SF-APP-DEMO-1: openFirstSource asks demoAsked first.
// SF-APP-FIRST-LOAD-1: through firstSourceKind; every read ends at READ_LIMIT.
global.READ_LIMIT = liftConst(DATA, 'READ_LIMIT');
const data = liftAll(DATA, ['withTimeLimit', 'readStopper', 'checkSnapshot', 'snapshotSource', 'failedSource', 'snapshotSourceFromText',
  'openSnapshotSource', 'servedByStartSfApp', 'launchTokenFrom', 'browserStore', 'openServerSession', 'openServerSource',
  'demoAsked', 'openDemoSource', 'firstSourceKind', 'openFirstSource', 'checkActionAnswer', 'sendOwnerAction']);

// SF-APP-MOCKUP-1: every function and table of the page in one scope; the
// status bar now draws icons with the page's own helpers.
const app = liftPage(PAGE).app;
// SF-APP-DEMO-1: onClick sends an owner action through runOwnerAction, which
// sends nothing in the demo. Lifted on its own, it calls the global
// sendOwnerAction that each click test below puts in place.
global.runOwnerAction = lift(PAGE, 'runOwnerAction');
// SF-APP-DEMO-1 review: onClick takes the words of its message from
// pauseToastText, which names the demo in the demo.
global.pauseToastText = lift(PAGE, 'pauseToastText');

const TOKEN = 'a1'.repeat(32);
const LAUNCH = 'b2'.repeat(32);
const SESSION = { ok: true, token: TOKEN, reason: null };
const at = (protocol, hostname, port, hash) => ({ protocol, hostname, port, hash: hash || '', pathname: '/' });
const served = hash => at('http:', '127.0.0.1', '50123', hash);
const answer = (status, text) => ({ ok: status >= 200 && status < 300, status, text: async () => text });

/* A sessionStorage stand-in, and a history stand-in that records its calls
 * in one shared log beside the fetches. */
function fakeStore(initial, throws) {
  const items = Object.assign({}, initial || {});
  return {
    items,
    getItem(k) { if (throws) { throw new Error('blocked'); } return Object.prototype.hasOwnProperty.call(items, k) ? items[k] : null; },
    setItem(k, v) { if (throws) { throw new Error('blocked'); } items[k] = String(v); },
  };
}
function fakeHistory(log) { return { replaceState(state, title, url) { log.push(['replaceState', url]); } }; }

// ---- where the page is served ----------------------------------------------------

test('the page knows Start-SfApp serves it only on http://127.0.0.1:<port>', () => {
  eq(data.servedByStartSfApp(served()), true, 'Start-SfApp');
  eq(data.servedByStartSfApp(at('https:', 'claude.ai', '')), false, 'an artifact');
  eq(data.servedByStartSfApp(at('file:', '', '')), false, 'a file');
  eq(data.servedByStartSfApp(at('http:', 'localhost', '50123')), false, 'localhost is not the address Start-SfApp opens');
  eq(data.servedByStartSfApp(at('https:', '127.0.0.1', '50123')), false, 'https');
  eq(data.servedByStartSfApp(at('http:', '127.0.0.1', '')), false, 'no port');
  eq(data.servedByStartSfApp(null), false, 'no location');
});

test('served by Start-SfApp, the page reads api/snapshot; anywhere else, the snapshot file', async () => {
  const asked = [];
  const get = async (url) => { asked.push(url); return answer(200, SAMPLE_TEXT); };
  const server = await data.openFirstSource(served(), SESSION, get);
  eq(server.kind, 'server', 'the server source');
  const file = await data.openFirstSource(at('https:', 'claude.ai', ''), null, get);
  eq(file.kind, 'snapshot', 'the snapshot source');
  eq(asked, ['api/snapshot', 'snapshot.json'], 'what each one read');
});

// ---- the session ---------------------------------------------------------------------

test('the launch token comes only from #launch=<64 hex> in the fragment', () => {
  eq(data.launchTokenFrom(served('#launch=' + LAUNCH)), LAUNCH, 'the fragment');
  eq(data.launchTokenFrom(served('')), null, 'no fragment');
  eq(data.launchTokenFrom(served('#launch=' + LAUNCH.toUpperCase())), null, 'capitals');
  eq(data.launchTokenFrom(served('#launch=abc')), null, 'too short');
  eq(data.launchTokenFrom(served('#launch=' + LAUNCH + '&x=1')), null, 'more after it');
});

test('the first load removes the launch token from the address bar first, trades it once, and keeps the session token', async () => {
  const log = [];
  const store = fakeStore();
  const post = async (url, init) => { log.push(['fetch', url, init.method, init.headers]); return answer(200, JSON.stringify(Object.assign({}, SESSION_DOC, { session: TOKEN }))); };
  const got = await data.openServerSession(served('#launch=' + LAUNCH), fakeHistory(log), store, post);
  eq(got, { ok: true, token: TOKEN, reason: null }, 'the session');
  eq(log[0], ['replaceState', '/'], 'the address bar first, before any request');
  eq(log[1], ['fetch', 'api/session', 'POST', { 'X-Sf-Launch': LAUNCH }], 'one POST with the launch header');
  eq(log.length, 2, 'nothing else');
  eq(store.items, { 'sf-session': TOKEN }, 'the session token in sessionStorage, and only it');
});

test('a reload in the same tab uses the kept session token and sends nothing', async () => {
  let called = false;
  const got = await data.openServerSession(served(''), fakeHistory([]), fakeStore({ 'sf-session': TOKEN }), async () => { called = true; return answer(200, '{}'); });
  eq(got, { ok: true, token: TOKEN, reason: null }, 'the session');
  eq(called, false, 'no request');
});

test('a kept value that is not a session token is no session', async () => {
  for (const kept of ['junk', TOKEN.toUpperCase(), TOKEN + '0', '']) {
    const got = await data.openServerSession(served(''), fakeHistory([]), fakeStore({ 'sf-session': kept }), async () => answer(200, '{}'));
    eq(got, { ok: false, token: null, reason: global.SERVER.noSession }, JSON.stringify(kept));
  }
});

test('a tab with no launch token and no kept session has no session, and says why', async () => {
  const got = await data.openServerSession(served(''), fakeHistory([]), fakeStore(), async () => answer(200, '{}'));
  eq(got.ok, false, 'no session');
  eq(got.reason, global.SERVER.noSession, 'reason');
  eq(global.SERVER.noSession, 'This browser tab has no session with Start-SfApp. Start Start-SfApp again: its address works once.', 'the words');
});

test('a spent or wrong launch token is refused, and the address bar is still cleaned', async () => {
  const log = [];
  const store = fakeStore();
  const got = await data.openServerSession(served('#launch=' + LAUNCH), fakeHistory(log), store, async () => answer(403, 'Start-SfApp refused the request.'));
  eq(got.ok, false, 'no session');
  eq(got.reason, global.SERVER.launchRefused, 'reason');
  // SF-APP-STALL-1 (review finding SR-10): another program can read the
  // address and use the launch token first. The owner then stops the run
  // that program holds, and starts a new one.
  eq(global.SERVER.launchRefused, 'Start-SfApp refused the address. Its address works once. Another program can have taken the session. Stop Start-SfApp and start it again.', 'the words');
  eq(log, [['replaceState', '/']], 'the token left the address bar');
  eq(store.items, {}, 'nothing kept');
});

test('a session answer not in the app-session shape is no session', async () => {
  for (const doc of [{ schemaVersion: 2, session: TOKEN }, { schemaVersion: 1, session: 'x' }, { schemaVersion: 1 }, [TOKEN],
    [Object.assign({}, SESSION_DOC, { session: TOKEN })]]) {
    const got = await data.openServerSession(served('#launch=' + LAUNCH), fakeHistory([]), fakeStore(), async () => answer(200, JSON.stringify(doc)));
    eq(got.ok, false, JSON.stringify(doc));
  }
  const thrown = await data.openServerSession(served('#launch=' + LAUNCH), fakeHistory([]), fakeStore(), async () => { throw new Error('down'); });
  eq(thrown, { ok: false, token: null, reason: global.SERVER.noAnswer }, 'no answer');
});

test('a browser that does not keep sessionStorage has no session, and says why', async () => {
  const got = await data.openServerSession(served('#launch=' + LAUNCH), fakeHistory([]), fakeStore({}, true), async () => answer(200, JSON.stringify(Object.assign({}, SESSION_DOC, { session: TOKEN }))));
  eq(got.ok, false, 'no session');
  eq(got.reason, global.SERVER.noStore, 'reason');
});

test('the store wrapper never throws', () => {
  const store = data.browserStore({ get sessionStorage() { throw new Error('blocked'); } });
  eq(store.get('k'), null, 'get');
  eq(store.set('k', 'v'), false, 'set');
  const real = data.browserStore({ sessionStorage: fakeStore() });
  eq(real.set('k', 'v'), true, 'set');
  eq(real.get('k'), 'v', 'get');
});

// ---- the server source -----------------------------------------------------------

test('the server source sends the session token in its header, never in a cookie or the address', async () => {
  let asked = null;
  const src = await data.openServerSource(SESSION, async (url, init) => { asked = { url, init }; return answer(200, SAMPLE_TEXT); });
  eq(asked.url, 'api/snapshot', 'the path, with no token');
  eq(asked.init.headers, { 'X-Sf-Session': TOKEN }, 'the header');
  eq(asked.init.credentials, 'omit', 'no cookie goes with it');
  eq(src.kind, 'server', 'kind');
  eq(await src.listRepositories(), { result: 'ok', reason: null, repositories: ['contoso/target', 'contoso/second-target'] }, 'list');
});

test('with no session, the server source reads nothing and is Not known with why', async () => {
  let called = false;
  const src = await data.openServerSource({ ok: false, token: null, reason: 'why' }, async () => { called = true; return answer(200, SAMPLE_TEXT); });
  eq(called, false, 'no request');
  eq(await src.listRepositories(), { result: 'not-known', reason: 'why', repositories: [] }, 'Not known');
  eq(src.kind, 'server', 'kind');
});

test('a refused or failed answer from Start-SfApp is Not known with the HTTP status', async () => {
  for (const status of [403, 404, 502, 504]) {
    const src = await data.openServerSource(SESSION, async () => answer(status, 'Start-SfApp refused the request.'));
    const list = await src.listRepositories();
    eq(list.result, 'not-known', 'result ' + status);
    eq(list.reason, 'Start-SfApp could not give what it read from GitHub. The answer was HTTP ' + status + '.', 'reason ' + status);
    eq(list.repositories, [], 'never an empty list as an answer');
  }
});

test('no answer from Start-SfApp is Not known, and says why', async () => {
  const src = await data.openServerSource(SESSION, async () => { throw new Error('connection refused'); });
  eq((await src.listRepositories()).reason, global.SERVER.noAnswer, 'reason');
  eq(global.SERVER.noAnswer, 'Start-SfApp did not answer. It stops at the end of its time limit. Start it again.', 'the words');
});

test('a snapshot from Start-SfApp that is not JSON, or of another version, is Not known by its own name', async () => {
  let src = await data.openServerSource(SESSION, async () => answer(200, '{ not json'));
  eq((await src.listRepositories()).reason, 'The answer of Start-SfApp is not valid JSON.', 'not JSON');
  const doc = JSON.parse(SAMPLE_TEXT);
  doc.schemaVersion = 5;
  src = await data.openServerSource(SESSION, async () => answer(200, JSON.stringify(doc)));
  eq((await src.listRepositories()).reason, 'The answer of Start-SfApp has schema version 5. This app reads versions 1, 2, 3 and 4.', 'version');
  // SF-APP-ONE-JOB-1: Start-SfApp stopped the read for an owner action.
  src = await data.openServerSource(SESSION, async () => answer(503, 'Not known: stopped'));
  eq((await src.listRepositories()).reason, 'Start-SfApp stopped the read, because an owner action came first.', 'stopped for an action');
});

test('the snapshot file keeps its own words', async () => {
  const src = await data.snapshotSourceFromText('{ not json');
  eq((await src.listRepositories()).reason, 'The file is not valid JSON.', 'reason');
  eq(src.kind, 'snapshot', 'kind');
});

// ---- the owner action --------------------------------------------------------------

test('an owner action is one POST of an app-action document to api/action, with the session header', async () => {
  let asked = null;
  await data.sendOwnerAction('pause', TOKEN, async (url, init) => { asked = { url, init }; return answer(200, JSON.stringify(ANSWER_DONE)); });
  eq(asked.url, 'api/action', 'the path');
  eq(asked.init.method, 'POST', 'the method');
  eq(asked.init.headers, { 'Content-Type': 'application/json', 'X-Sf-Session': TOKEN }, 'the media type and the session header');
  eq(asked.init.credentials, 'omit', 'no cookie');
  eq(asked.init.body, '{"schemaVersion":1,"action":"pause"}', 'the body');
  const sent = JSON.parse(asked.init.body);
  eq(Object.keys(sent).sort(), ACTION_SCHEMA.required.slice().sort(), 'only the fields the schema names');
});

test('the page sends only the actions the schema names, and nothing with no session', async () => {
  eq(global.SERVER.actions, ACTION_SCHEMA.properties.action.enum, 'the same list');
  let called = false;
  const stub = async () => { called = true; return answer(200, '{}'); };
  const merge = await data.sendOwnerAction('merge', TOKEN, stub);
  eq(merge.result, 'not-known', 'an unknown action');
  const none = await data.sendOwnerAction('pause', null, stub);
  eq(none, { result: 'refused', paused: null, lines: [global.SERVER.noSession] }, 'no session');
  eq(called, false, 'no request');
});

test('an answer in the app-action-answer shape is shown as it is', async () => {
  const done = await data.sendOwnerAction('pause', TOKEN, async () => answer(200, JSON.stringify(ANSWER_DONE)));
  eq(done, { result: 'done', paused: true, lines: ANSWER_DONE.lines }, 'done');
  const refused = await data.sendOwnerAction('pause', TOKEN, async () => answer(400, JSON.stringify(ANSWER_REFUSED)));
  eq(refused, { result: 'refused', paused: null, lines: ANSWER_REFUSED.lines }, 'refused, HTTP 400');
});

test('an answer that is not in the shape is Not known, never done', async () => {
  const bad = [
    ['another version', Object.assign({}, ANSWER_DONE, { schemaVersion: 2 })],
    ['a result the schema does not know', Object.assign({}, ANSWER_DONE, { result: 'maybe' })],
    ['paused that is text', Object.assign({}, ANSWER_DONE, { paused: 'true' })],
    ['no lines', Object.assign({}, ANSWER_DONE, { lines: [] })],
    ['a line that is not text', Object.assign({}, ANSWER_DONE, { lines: [7] })],
    ['a list', [ANSWER_DONE]],
  ];
  ok(ANSWER_SCHEMA.properties.result.enum.length === 3, 'the schema has three results');
  for (const [what, doc] of bad) {
    const got = await data.sendOwnerAction('pause', TOKEN, async () => answer(200, JSON.stringify(doc)));
    eq(got.result, 'not-known', what);
    eq(got.paused, null, what + ': paused');
  }
});

test('a refusal of the request (HTTP 4xx, before any write) says nothing was written', async () => {
  for (const status of [403, 404, 405, 415]) {
    const got = await data.sendOwnerAction('pause', TOKEN, async () => answer(status, 'Start-SfApp refused the request.'));
    eq(got, { result: 'refused', paused: null, lines: ['Start-SfApp refused the request (HTTP ' + status + '). It wrote nothing.'] }, 'HTTP ' + status);
  }
});

test('an answer that is not JSON after the request was taken is Not known', async () => {
  const got = await data.sendOwnerAction('pause', TOKEN, async () => answer(502, 'Bad gateway'));
  eq(got, { result: 'not-known', paused: null, lines: ['Not known: Start-SfApp gave an answer the app cannot read. The answer was HTTP 502.'] }, 'HTTP 502');
});

test('no answer to an owner action is Not known, and says GitHub may have the write', async () => {
  const got = await data.sendOwnerAction('resume', TOKEN, async () => { throw new Error('connection refused'); });
  eq(got, { result: 'not-known', paused: null, lines: [global.SERVER.actionNoAnswer] }, 'answer');
  eq(global.SERVER.actionNoAnswer, 'Not known: Start-SfApp did not answer. The app does not know if GitHub took the write.', 'the words');
});

// ---- the page --------------------------------------------------------------------

// SF-APP-DESIGN-A-1, the owner's decision of 2026-12-31: no page says a source.
test('the top bar offers Pause only when Start-SfApp serves the page', () => {
  for (const [sourceKind, pause] of [['server', true], ['snapshot', false]]) {
    const m = modelOf(app, JSON.parse(SAMPLE_TEXT).repositories[0], { sourceKind });
    eq(/data-open="pause"/.test(app.toolsHTML(m)), pause, sourceKind + ': the Pause button');
    // A pause that is on: the band says it, and removes it only where the page can write.
    eq(/data-open="pause"/.test(app.bandsHTML(Object.assign(m, { paused: true }))), pause, sourceKind + ': Remove the pause');
  }
});

test('Connections names the server source', () => {
  const entry = JSON.parse(SAMPLE_TEXT).repositories[0];
  const rows = app.connectionsOf('server', null, entry, Date.parse('2026-11-28T12:30:00Z'));
  eq(rows[0], { name: 'Start-SfApp on this PC', state: 'Read', detail: 'The read of GitHub started at ' + app.localTime('2026-11-28T12:00:00Z', Date.parse('2026-11-28T12:30:00Z')) + ', 30 minutes ago.' }, 'first row');
  const failed = app.connectionsOf('server', { result: 'not-known', reason: 'Start-SfApp did not answer.', repositories: [] }, null, Date.now());
  eq(failed[0], { name: 'Start-SfApp on this PC', state: 'Not known', detail: 'Start-SfApp did not answer.' }, 'Not known');
});

// SF-APP-DESIGN-A-1: Start-SfApp serves one repository, so there is no choice.
test('the page of Start-SfApp shows the repository as text, with nothing to open', () => {
  const m = modelOf(app, JSON.parse(SAMPLE_TEXT).repositories[0], { sourceKind: 'server', list: { result: 'ok', reason: null, repositories: ['contoso/target', 'contoso/other'] } });
  ok(app.toolsHTML(m).startsWith('<p class="repo"><span>contoso/target</span></p>'), app.toolsHTML(m));
  eq(/data-open="picker"/.test(app.toolsHTML(m) + app.detailHTML('settings', 'repository', m)), false, 'no dialog, in the top bar or in Settings');
});

test('the Pause part holds a choice, says what the pause does, and says Cancel', () => {
  const body = app.pauseBody({ state: 'choose', answer: null });
  ok(/<button[^>]*data-action="pause"/.test(body), 'the pause button');
  ok(/<button[^>]*data-action="resume"/.test(body), 'the resume button');
  // The owner's walk of 2026-12-31: what it does for the owner, and no word of
  // how it works. The account of gh shows only when the write is refused.
  ok(body.includes(global.PAUSE_WORDS.choose) && body.includes(global.PAUSE_WORDS.runs), 'what the pause does');
  eq(/label|control issue|\bgh\b|Start-SfApp|owners/.test(body), false, 'no word of how it works');
  const steps = fs.readFileSync(path.join(REPO, 'src/SoftwareFactory/Private/steps/Get-SfNextStep.ps1'), 'utf8');
  ok(steps.includes('The factory is paused. $none'), 'the step table starts no worker while the pause is on');
  const html = app.partHTML('pause', body, false);
  eq(html.match(/data-close="pause"[^>]*>([^<]*)</)[1], 'Cancel', 'Cancel while it holds a choice');
  eq(global.PARTS.pause.button, 'Cancel', 'the part table');
});

test('the Pause part shows the answer with no action button, and says Close', () => {
  const body = app.pauseBody({ state: 'answer', answer: { result: 'done', paused: true, lines: ANSWER_DONE.lines } });
  eq(/data-action=/.test(body), false, 'no action button');
  ok(body.includes(global.PAUSE_WORDS.on), 'what the pause does');
  eq(ANSWER_DONE.lines.some(line => body.includes(app.esc(line))), false, 'no word of how it works');
  const said = app.pauseBody({ state: 'answer', answer: { result: 'refused', paused: null, lines: ANSWER_REFUSED.lines } });
  for (const line of ANSWER_REFUSED.lines) { ok(said.includes(app.esc(line)), 'a refusal says why: ' + line); }
  ok(body.includes('The pause: On.'), 'the pause read back');
  const html = app.partHTML('pause', body, true);
  eq(html.match(/data-close="pause"[^>]*>([^<]*)</)[1], 'Close', 'Close when it only shows information');
  eq(global.PARTS.pause.doneButton, 'Close', 'the part table');
});

test('the Pause part shows Not known for a pause it could not read, and while it waits', () => {
  const nk = app.pauseBody({ state: 'answer', answer: { result: 'not-known', paused: null, lines: [global.SERVER.actionNoAnswer] } });
  ok(nk.includes('The pause: Not known.'), 'Not known');
  ok(nk.includes(app.esc(global.SERVER.actionNoAnswer)), 'why');
  const off = app.pauseBody({ state: 'answer', answer: { result: 'done', paused: false, lines: ['x'] } });
  ok(off.includes('The pause: Off.') && off.includes(global.PAUSE_WORDS.off), 'off');
  const late = app.pauseBody({ state: 'answer', answer: { result: 'not-known', paused: true, lines: ['The write can have happened.'] } });
  ok(late.includes('The write can have happened.') && !late.includes(global.PAUSE_WORDS.on), 'an answer that is not done keeps its reason');
  const waiting = app.pauseBody({ state: 'sending', answer: null });
  eq(/data-action=/.test(waiting), false, 'no action button while it waits');
  ok(waiting.includes('The app changes the pause on GitHub.'), 'it says what happens');
});

test('the Pause part escapes what the server says', () => {
  const body = app.pauseBody({ state: 'answer', answer: { result: 'refused', paused: null, lines: ['<img src=x onerror=alert(1)>'] } });
  eq(body.includes('<img'), false, 'no tag from the answer');
});

test('a second click while Start-SfApp writes sends nothing, and an answer after Close is not shown', async () => {
  const onClick = lift(PAGE, 'onClick');
  let release = null;
  const sent = [];
  global.sendOwnerAction = (action, token) => { sent.push([action, token]); return new Promise(r => { release = r; }); };
  global.paintParts = () => {};
  global.paint = () => {}; // SF-APP-DEMO-1: the status bar repaints after an answer
  global.closePart = () => {}; // SF-APP-PAUSE-STATE-1: a new action closes the old message
  // SF-APP-MOCKUP-1: the answer also shows a message at the bottom, and the
  // status bar keeps the pause that Start-SfApp read back.
  const toasts = [];
  global.showToast = text => { toasts.push(text); };
  global.ui = { pause: { state: 'choose', answer: null }, session: SESSION, source: { kind: 'server' }, writes: [], fresh: {}, actions: 0 };
  const button = { getAttribute: name => (name === 'data-action' ? 'pause' : null) };
  const click = { target: { closest: sel => (sel === '[data-action]' ? button : null) } };
  const first = onClick(click);
  const second = onClick(click);
  await second;
  eq(sent, [['pause', TOKEN]], 'one write, with the session token');
  eq(global.ui.pause.state, 'sending', 'it waits');
  release({ result: 'done', paused: true, lines: ['x'] });
  await first;
  eq(global.ui.pause.state, 'answer', 'the answer is shown');
  eq(toasts, ['The pause: On.'], 'one message, with the pause read back');
  eq(global.ui.paused, true, 'the status bar shows the pause read back');
  // The part closes while a write runs: the late answer goes nowhere.
  global.ui = { pause: { state: 'choose', answer: null }, session: SESSION, source: { kind: 'server' }, writes: [], fresh: {}, actions: 0 };
  let paints = 0;
  global.paintParts = () => { paints++; };
  const third = onClick(click);
  global.ui.pause = null;
  paints = 0;
  release({ result: 'done', paused: true, lines: ['x'] });
  await third;
  eq(global.ui.pause, null, 'nothing reopens');
  eq(paints, 0, 'the late answer paints nothing');
  eq(toasts.length, 1, 'the late answer shows no message');
});

test('an answer with no pause read leaves the pause of the status bar Not known', async () => {
  // SF-APP-MOCKUP-1: the status bar shows the pause only from what
  // Start-SfApp read back (hard rule 13); an answer from before stays no guess.
  const onClick = lift(PAGE, 'onClick');
  const toasts = [];
  global.showToast = text => { toasts.push(text); };
  global.paintParts = () => {};
  global.paint = () => {}; // SF-APP-DEMO-1: the status bar repaints after an answer
  global.closePart = () => {}; // SF-APP-PAUSE-STATE-1: a new action closes the old message
  global.sendOwnerAction = async () => ({ result: 'not-known', paused: null, lines: ['x'] });
  global.ui = { pause: { state: 'choose', answer: null }, session: SESSION, source: { kind: 'server' }, writes: [], fresh: {}, actions: 0, paused: true };
  const button = { getAttribute: name => (name === 'data-action' ? 'resume' : null) };
  await onClick({ target: { closest: sel => (sel === '[data-action]' ? button : null) } });
  eq(global.ui.paused, null, 'Not known, not the old On');
  eq(toasts, ['The pause: Not known.'], 'the message says Not known');
});

run('app server');
