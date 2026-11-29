/* SF-APP-LOCAL-1: the page that Start-SfApp serves (design section 11, The
 * local server).
 *
 * - The page knows Start-SfApp serves it when it is on http://127.0.0.1:<port>.
 *   Then it reads api/snapshot (the server source); anywhere else it reads the
 *   snapshot file, as before.
 * - A failed read is Not known with why, never an empty list (hard rule 13).
 * - The owner action is a POST of one app-action document; an answer that is
 *   not in the app-action-answer shape is Not known, never done.
 * - The page shows the source it reads, and the Pause part only when
 *   Start-SfApp serves it. The Pause part says Cancel while it holds a choice,
 *   and Close when it only shows the answer (hard rule 10).
 *
 * Every function here is lifted out of the app's own files and run.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftAll, liftConst, test, eq, ok, run, REPO } = require('./_harness');

const DATA = 'src/app/external/data.js';
const PAGE = 'src/app/index.html';
const SAMPLE_TEXT = fs.readFileSync(path.join(REPO, 'schemas/samples/app-snapshot.json'), 'utf8');
const ANSWER_DONE = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-action-answer.json'), 'utf8'));
const ANSWER_REFUSED = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-action-answer.refused.json'), 'utf8'));
const ACTION_SCHEMA = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/app-action.schema.json'), 'utf8'));
const ANSWER_SCHEMA = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/app-action-answer.schema.json'), 'utf8'));

global.LIVE = liftConst(DATA, 'LIVE');
global.SERVER = liftConst(DATA, 'SERVER');
const data = liftAll(DATA, ['checkSnapshot', 'snapshotSource', 'liveSource', 'failedSource', 'snapshotSourceFromText',
  'openSnapshotSource', 'servedByStartSfApp', 'openServerSource', 'openFirstSource', 'checkActionAnswer', 'sendOwnerAction']);

for (const c of ['STAGE_ORDER', 'STATE_WORDS', 'CI_WORDS', 'REVIEW_WORDS', 'RUN_WORDS', 'PARTS', 'LIMITS', 'SOURCE_WORDS']) {
  global[c] = liftConst(PAGE, c);
}
const app = liftAll(PAGE, ['stageOf', 'workTypeOf', 'plainReason', 'statusOf', 'runWords', 'jobView', 'boardOf',
  'connectionsOf', 'newestStatusWrite', 'fmtTime', 'ageWords', 'esc', 'href', 'partHTML', 'pickerBody', 'barHTML', 'pauseBody']);

const at = (protocol, hostname, port) => ({ protocol, hostname, port });
const answer = (status, text) => ({ ok: status >= 200 && status < 300, status, text: async () => text });

// ---- where the page is served ----------------------------------------------------

test('the page knows Start-SfApp serves it only on http://127.0.0.1:<port>', () => {
  eq(data.servedByStartSfApp(at('http:', '127.0.0.1', '50123')), true, 'Start-SfApp');
  eq(data.servedByStartSfApp(at('https:', 'claude.ai', '')), false, 'an artifact');
  eq(data.servedByStartSfApp(at('file:', '', '')), false, 'a file');
  eq(data.servedByStartSfApp(at('http:', 'localhost', '50123')), false, 'localhost is not the address Start-SfApp prints');
  eq(data.servedByStartSfApp(at('https:', '127.0.0.1', '50123')), false, 'https');
  eq(data.servedByStartSfApp(at('http:', '127.0.0.1', '')), false, 'no port');
  eq(data.servedByStartSfApp(null), false, 'no location');
});

test('served by Start-SfApp, the page reads api/snapshot; anywhere else, the snapshot file', async () => {
  const asked = [];
  const get = async (url) => { asked.push(url); return answer(200, SAMPLE_TEXT); };
  const server = await data.openFirstSource(at('http:', '127.0.0.1', '50123'), get);
  eq(server.kind, 'server', 'the server source');
  const file = await data.openFirstSource(at('https:', 'claude.ai', ''), get);
  eq(file.kind, 'snapshot', 'the snapshot source');
  eq(asked, ['api/snapshot', 'snapshot.json'], 'what each one read');
});

// ---- the server source -----------------------------------------------------------

test('the server source reads the snapshot Start-SfApp built', async () => {
  const src = await data.openServerSource(async () => answer(200, SAMPLE_TEXT));
  eq(src.kind, 'server', 'kind');
  eq(await src.listRepositories(), { result: 'ok', reason: null, repositories: ['contoso/target', 'contoso/second-target'] }, 'list');
  eq((await src.readRepository('contoso/target')).result, 'ok', 'read');
});

test('a refused or failed answer from Start-SfApp is Not known with the HTTP status', async () => {
  for (const status of [403, 404, 502]) {
    const src = await data.openServerSource(async () => answer(status, 'Start-SfApp refused the request.'));
    const list = await src.listRepositories();
    eq(src.kind, 'server', 'kind ' + status);
    eq(list.result, 'not-known', 'result ' + status);
    eq(list.reason, 'Start-SfApp could not give the snapshot. The answer was HTTP ' + status + '.', 'reason ' + status);
    eq(list.repositories, [], 'never an empty list as an answer');
    eq((await src.readRepository('contoso/target')).result, 'not-known', 'a read too');
  }
});

test('no answer from Start-SfApp is Not known, and says why', async () => {
  const src = await data.openServerSource(async () => { throw new Error('connection refused'); });
  eq((await src.listRepositories()).reason, global.SERVER.noAnswer, 'reason');
  eq(global.SERVER.noAnswer, 'Start-SfApp did not answer. It stops at the end of its time limit. Start it again.', 'the words');
});

test('a snapshot from Start-SfApp that is not JSON, or of another version, is Not known by its own name', async () => {
  let src = await data.openServerSource(async () => answer(200, '{ not json'));
  eq((await src.listRepositories()).reason, 'The snapshot from Start-SfApp is not valid JSON.', 'not JSON');
  const doc = JSON.parse(SAMPLE_TEXT);
  doc.schemaVersion = 2;
  src = await data.openServerSource(async () => answer(200, JSON.stringify(doc)));
  eq((await src.listRepositories()).reason, 'The snapshot from Start-SfApp has schema version 2. This app reads version 1.', 'version');
  eq(src.kind, 'server', 'kind');
});

test('the snapshot file keeps its own words', async () => {
  const src = await data.snapshotSourceFromText('{ not json');
  eq((await src.listRepositories()).reason, 'The snapshot file is not valid JSON.', 'reason');
  eq(src.kind, 'snapshot', 'kind');
});

// ---- the owner action --------------------------------------------------------------

test('an owner action is one POST of an app-action document, to api/action', async () => {
  let asked = null;
  await data.sendOwnerAction('pause', async (url, init) => { asked = { url, init }; return answer(200, JSON.stringify(ANSWER_DONE)); });
  eq(asked.url, 'api/action', 'the path');
  eq(asked.init.method, 'POST', 'the method');
  eq(asked.init.headers, { 'Content-Type': 'application/json' }, 'the media type');
  eq(asked.init.body, '{"schemaVersion":1,"action":"pause"}', 'the body');
  const sent = JSON.parse(asked.init.body);
  eq(Object.keys(sent).sort(), ACTION_SCHEMA.required.slice().sort(), 'only the fields the schema names');
  ok(ACTION_SCHEMA.properties.action.enum.includes(sent.action), 'an action the schema knows');
});

test('the page sends only the actions the schema names, and asks nothing for another', async () => {
  eq(global.SERVER.actions, ACTION_SCHEMA.properties.action.enum, 'the same list');
  let called = false;
  const got = await data.sendOwnerAction('merge', async () => { called = true; return answer(200, '{}'); });
  eq(called, false, 'no request');
  eq(got.result, 'not-known', 'result');
  eq(got.paused, null, 'paused');
});

test('an answer in the app-action-answer shape is shown as it is', async () => {
  const done = await data.sendOwnerAction('pause', async () => answer(200, JSON.stringify(ANSWER_DONE)));
  eq(done, { result: 'done', paused: true, lines: ANSWER_DONE.lines }, 'done');
  const refused = await data.sendOwnerAction('pause', async () => answer(400, JSON.stringify(ANSWER_REFUSED)));
  eq(refused, { result: 'refused', paused: null, lines: ANSWER_REFUSED.lines }, 'refused, HTTP 400');
});

test('an answer that is not in the shape is Not known, never done: <case>', async () => {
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
    const got = await data.sendOwnerAction('pause', async () => answer(200, JSON.stringify(doc)));
    eq(got.result, 'not-known', what);
    eq(got.paused, null, what + ': paused');
  }
  const notJson = await data.sendOwnerAction('pause', async () => answer(403, 'Start-SfApp refused the request.'));
  eq(notJson.result, 'not-known', 'not JSON');
  eq(notJson.lines, ['Not known: Start-SfApp gave an answer the app cannot read. The answer was HTTP 403.'], 'not JSON: lines');
});

test('no answer to an owner action is Not known, and says GitHub may have the write', async () => {
  const got = await data.sendOwnerAction('resume', async () => { throw new Error('connection refused'); });
  eq(got, { result: 'not-known', paused: null, lines: [global.SERVER.actionNoAnswer] }, 'answer');
  eq(global.SERVER.actionNoAnswer, 'Not known: Start-SfApp did not answer. The app does not know if GitHub took the write.', 'the words');
});

// ---- the page --------------------------------------------------------------------

test('the status bar names the source, and offers Pause only when Start-SfApp serves the page', () => {
  const server = app.barHTML({ repository: 'contoso/target', actions: 0, problems: 0, readAt: null, sourceKind: 'server' });
  ok(server.includes('Source: Start-SfApp on this PC'), 'the server source');
  ok(/data-open="pause"/.test(server), 'the Pause button');
  const file = app.barHTML({ repository: 'contoso/target', actions: 0, problems: 0, readAt: null, sourceKind: 'snapshot' });
  ok(file.includes('Source: Snapshot file'), 'the snapshot source');
  eq(/data-open="pause"/.test(file), false, 'no Pause button');
  const none = app.barHTML({ repository: null, actions: 0, problems: 0, readAt: null, sourceKind: 'live' });
  eq(/data-open="pause"/.test(none), false, 'no Pause button for the live source');
});

test('Connections names the server source', () => {
  const entry = JSON.parse(SAMPLE_TEXT).repositories[0];
  const rows = app.connectionsOf('server', null, entry, Date.parse('2026-11-28T12:30:00Z'));
  eq(rows[0], { name: 'Start-SfApp on this PC', state: 'Read', detail: 'GitHub was read at 2026-11-28 12:00 UTC, 30 minutes ago.' }, 'first row');
  const failed = app.connectionsOf('server', { result: 'not-known', reason: 'Start-SfApp could not give the snapshot. The answer was HTTP 502.', repositories: [] }, null, Date.now());
  eq(failed[0], { name: 'Start-SfApp on this PC', state: 'Not known', detail: 'Start-SfApp could not give the snapshot. The answer was HTTP 502.' }, 'Not known');
});

test('the picker offers the server source only when Start-SfApp serves the page', () => {
  const list = { result: 'ok', reason: null, repositories: ['contoso/target'] };
  const served = app.pickerBody({ sourceKind: 'server', list, chosen: 'contoso/target', serverOffered: true });
  ok(/name="source" value="server" checked/.test(served), 'the server source, chosen');
  const file = app.pickerBody({ sourceKind: 'snapshot', list, chosen: 'contoso/target', serverOffered: false });
  eq(/value="server"/.test(file), false, 'no server source');
});

test('the Pause part holds a choice, says what each action writes, and says Cancel', () => {
  const body = app.pauseBody({ state: 'choose', answer: null });
  ok(/<button[^>]*data-action="pause"/.test(body), 'the pause button');
  ok(/<button[^>]*data-action="resume"/.test(body), 'the resume button');
  ok(body.includes('The app adds the pause label to the control issue.'), 'what pause writes');
  ok(body.includes('The app removes the pause label from the control issue.'), 'what resume writes');
  const html = app.partHTML('pause', body, false);
  eq(html.match(/data-close="pause"[^>]*>([^<]*)</)[1], 'Cancel', 'Cancel while it holds a choice');
  eq(global.PARTS.pause.button, 'Cancel', 'the part table');
});

test('the Pause part shows the answer with no action button, and says Close', () => {
  const body = app.pauseBody({ state: 'answer', answer: { result: 'done', paused: true, lines: ANSWER_DONE.lines } });
  eq(/data-action=/.test(body), false, 'no action button');
  for (const line of ANSWER_DONE.lines) { ok(body.includes(app.esc(line)), 'line: ' + line); }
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
  ok(off.includes('The pause: Off.'), 'off');
  const waiting = app.pauseBody({ state: 'sending', answer: null });
  eq(/data-action=/.test(waiting), false, 'no action button while it waits');
  ok(waiting.includes('Start-SfApp writes to GitHub.'), 'it says what happens');
});

test('the Pause part escapes what the server says', () => {
  const body = app.pauseBody({ state: 'answer', answer: { result: 'refused', paused: null, lines: ['<img src=x onerror=alert(1)>'] } });
  eq(body.includes('<img'), false, 'no tag from the answer');
});

run('app server');
