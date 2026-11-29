/* The Software Factory app's one data interface (SF-APP-1, design section 11).
 *
 * CLAUDE.md hard rule 2: every read and write the app makes that leaves the
 * page lives in this folder, so the rest of the app is plain functions that
 * tests can drive.
 *
 * ONE INTERFACE. The app reads through a source with two methods, both async
 * so that a live source can read GitHub later with no change to the app:
 *
 *   listRepositories() -> { result: 'ok' | 'not-known', reason, repositories: [<owner>/<name>] }
 *   readRepository(name) -> { result: 'ok' | 'not-known', reason, repository: <app-snapshot entry> | null }
 *
 * The repository entry has the shape of one entry of the app-snapshot schema
 * (schemas/app-snapshot.schema.json). UNKNOWN IS ITS OWN ANSWER (hard rule 13):
 * a file that could not be read, or has another schema version, is
 * 'not-known' with a reason, never an empty list.
 *
 * Three sources:
 * - snapshot: a document that tools/Export-SfAppSnapshot.ps1 wrote, read from
 *   a file published beside the page or opened by the owner;
 * - server: the snapshot that Start-SfApp builds fresh from GitHub for each
 *   GET api/snapshot, when Start-SfApp serves the page on 127.0.0.1
 *   (SF-APP-LOCAL-1, design section 11, The local server). gh holds the
 *   GitHub sign-in on the PC; the page never sees a token;
 * - live: GitHub itself. How an installed Claude desktop artifact reads
 *   GitHub is not proven yet (SF-APP-PROBE-1), so this source answers Not
 *   known for everything and says why.
 *
 * ONE WRITE. When Start-SfApp serves the page, sendOwnerAction sends one owner
 * action (schema app-action) to POST api/action. Start-SfApp makes the one
 * GitHub call and answers (schema app-action-answer). An answer that is not
 * in that shape is Not known, never done.
 */
'use strict';

const LIVE = {
  reason: 'The app cannot read GitHub yet. SF-APP-PROBE-1 proves how.',
};

/* What the page needs to talk to Start-SfApp. The actions are the enum of
 * schemas/app-action.schema.json; a node test holds the two lists equal. */
const SERVER = {
  snapshotPath: 'api/snapshot',
  actionPath: 'api/action',
  actions: ['pause', 'resume'],
  noAnswer: 'Start-SfApp did not answer. It stops at the end of its time limit. Start it again.',
  actionNoAnswer: 'Not known: Start-SfApp did not answer. The app does not know if GitHub took the write.',
};

/* Checks the parts of a snapshot document that the source itself reads: the
 * version first, by name, then the list of repositories. The app's own
 * readers check each part they show. noun names where the document came from. */
function checkSnapshot(doc, noun) {
  const name = noun || 'The snapshot file';
  if (!doc || typeof doc !== 'object' || Array.isArray(doc)) {
    return { ok: false, reason: name + ' is not one JSON object.' };
  }
  if (doc.schemaVersion !== 1) {
    return { ok: false, reason: name + ' has schema version ' + String(doc.schemaVersion) + '. This app reads version 1.' };
  }
  if (!Array.isArray(doc.repositories)) {
    return { ok: false, reason: name + ' has no list of repositories.' };
  }
  for (const entry of doc.repositories) {
    if (!entry || typeof entry !== 'object' || typeof entry.repository !== 'string' || !entry.repository) {
      return { ok: false, reason: name + ' has a repository entry with no name.' };
    }
  }
  return { ok: true, reason: null };
}

/* A source that could not read anything: every answer is Not known. */
function failedSource(reason, kind) {
  return {
    kind: kind || 'snapshot',
    async listRepositories() { return { result: 'not-known', reason, repositories: [] }; },
    async readRepository() { return { result: 'not-known', reason, repository: null }; },
  };
}

/* The snapshot source over one parsed document. Each answer is a copy, so
 * nothing the app does can change what was read. */
function snapshotSource(doc, kind) {
  const sourceKind = kind || 'snapshot';
  const checked = checkSnapshot(doc, sourceKind === 'server' ? 'The snapshot from Start-SfApp' : 'The snapshot file');
  if (!checked.ok) { return failedSource(checked.reason, sourceKind); }
  const text = JSON.stringify(doc);
  const copy = () => JSON.parse(text);
  const where = sourceKind === 'server' ? 'The snapshot from Start-SfApp' : 'The snapshot file';
  return {
    kind: sourceKind,
    async listRepositories() {
      return { result: 'ok', reason: null, repositories: copy().repositories.map(r => r.repository) };
    },
    async readRepository(name) {
      const entry = copy().repositories.find(r => r.repository === name);
      if (!entry) {
        return { result: 'not-known', reason: where + ' holds no repository ' + String(name) + '.', repository: null };
      }
      return { result: 'ok', reason: null, repository: entry };
    },
  };
}

/* The live source. It reads nothing until SF-APP-PROBE-1 proves how. */
function liveSource() {
  return {
    kind: 'live',
    async listRepositories() { return { result: 'not-known', reason: LIVE.reason, repositories: [] }; },
    async readRepository() { return { result: 'not-known', reason: LIVE.reason, repository: null }; },
  };
}

/* The snapshot source from the text of a snapshot document. */
async function snapshotSourceFromText(text, kind) {
  const sourceKind = kind || 'snapshot';
  let doc;
  try { doc = JSON.parse(text); } catch (e) {
    return failedSource((sourceKind === 'server' ? 'The snapshot from Start-SfApp' : 'The snapshot file') + ' is not valid JSON.', sourceKind);
  }
  return snapshotSource(doc, sourceKind);
}

/* The snapshot source from a file published beside the page (an artifact's
 * supporting file). fetchImpl is the page's own fetch; a test gives a stand-in. */
async function openSnapshotSource(url, fetchImpl) {
  const get = fetchImpl || ((u) => fetch(u, { cache: 'no-store' }));
  let answer;
  try { answer = await get(url); } catch (e) { return failedSource('The app could not read the snapshot file.'); }
  if (!answer || !answer.ok) {
    return failedSource('The app could not read the snapshot file. The answer was HTTP ' + String(answer && answer.status) + '.');
  }
  let text;
  try { text = await answer.text(); } catch (e) { return failedSource('The app could not read the snapshot file.'); }
  return snapshotSourceFromText(text);
}

/* The snapshot source from a file the owner opened with the file control. */
async function openSnapshotFile(file) {
  let text;
  try { text = await file.text(); } catch (e) { return failedSource('The app could not read the snapshot file.'); }
  return snapshotSourceFromText(text);
}

/* True when Start-SfApp serves the page: http on 127.0.0.1 with a port, the
 * one address Start-SfApp prints (design section 11, The local server). */
function servedByStartSfApp(loc) {
  return !!loc && loc.protocol === 'http:' && loc.hostname === '127.0.0.1' && /^[0-9]+$/.test(String(loc.port || ''));
}

/* The server source: the snapshot Start-SfApp builds fresh from GitHub. The
 * session cookie goes with the request (same origin); the page holds no token. */
async function openServerSource(fetchImpl) {
  const get = fetchImpl || ((u) => fetch(u, { cache: 'no-store', credentials: 'same-origin' }));
  let answer;
  try { answer = await get(SERVER.snapshotPath); } catch (e) { return failedSource(SERVER.noAnswer, 'server'); }
  if (!answer || !answer.ok) {
    return failedSource('Start-SfApp could not give the snapshot. The answer was HTTP ' + String(answer && answer.status) + '.', 'server');
  }
  let text;
  try { text = await answer.text(); } catch (e) { return failedSource(SERVER.noAnswer, 'server'); }
  return snapshotSourceFromText(text, 'server');
}

/* The first source the page reads: the server source when Start-SfApp serves
 * the page, the snapshot file beside the page anywhere else. */
async function openFirstSource(loc, fetchImpl) {
  return servedByStartSfApp(loc) ? openServerSource(fetchImpl) : openSnapshotSource('snapshot.json', fetchImpl);
}

/* An answer of Start-SfApp to an owner action, checked against the shape of
 * schemas/app-action-answer.schema.json. Anything else is null. */
function checkActionAnswer(doc) {
  if (!doc || typeof doc !== 'object' || Array.isArray(doc)) { return null; }
  if (doc.schemaVersion !== 1) { return null; }
  if (!['done', 'refused', 'not-known'].includes(doc.result)) { return null; }
  if (!(doc.paused === true || doc.paused === false || doc.paused === null)) { return null; }
  if (!Array.isArray(doc.lines) || !doc.lines.length || !doc.lines.every(l => typeof l === 'string' && l.length)) { return null; }
  return { result: doc.result, paused: doc.paused, lines: doc.lines.slice() };
}

/* Sends one owner action to Start-SfApp. The answer is { result, paused,
 * lines }; anything Start-SfApp did not say in the answer's shape is Not
 * known. An action outside the list is never sent. */
async function sendOwnerAction(action, fetchImpl) {
  const notKnown = line => ({ result: 'not-known', paused: null, lines: [line] });
  if (!SERVER.actions.includes(action)) { return notKnown('Not known: the app knows no such action. It sent nothing.'); }
  const post = fetchImpl || ((u, init) => fetch(u, init));
  const init = {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ schemaVersion: 1, action }),
    cache: 'no-store',
    credentials: 'same-origin',
  };
  let answer;
  try { answer = await post(SERVER.actionPath, init); } catch (e) { return notKnown(SERVER.actionNoAnswer); }
  const status = String(answer && answer.status);
  let doc = null;
  try { doc = JSON.parse(await answer.text()); } catch (e) { doc = undefined; }
  const checked = doc === undefined ? null : checkActionAnswer(doc);
  return checked || notKnown('Not known: Start-SfApp gave an answer the app cannot read. The answer was HTTP ' + status + '.');
}
