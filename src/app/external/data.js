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
 * 'not-known' with a reason, never an empty list. Every fetched read, and
 * the load of the demo script, ends at READ_LIMIT: a read past it is
 * stopped and is 'not-known' with why (SF-APP-FIRST-LOAD-1).
 *
 * Four sources:
 * - snapshot: a document that tools/Export-SfAppSnapshot.ps1 wrote, read from
 *   a file published beside the page or opened by the owner;
 * - server: the snapshot that Start-SfApp builds fresh from GitHub for each
 *   GET api/snapshot, when Start-SfApp serves the page on 127.0.0.1
 *   (SF-APP-LOCAL-1, design section 11, The local server). gh holds the
 *   GitHub sign-in on the PC; the page never sees a token;
 * - live: GitHub itself. How an installed Claude desktop artifact reads
 *   GitHub is not proven yet (SF-APP-PROBE-1), so this source answers Not
 *   known for everything and says why;
 * - demo: the example data of the demo mode, from a script file beside the
 *   page, when the address has ?demo (SF-APP-DEMO-1). It reads nothing from
 *   GitHub, and the page sends no owner action in the demo.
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
  sessionPath: 'api/session',
  snapshotPath: 'api/snapshot',
  actionPath: 'api/action',
  storeKey: 'sf-session',
  actions: ['pause', 'resume'],
  noAnswer: 'Start-SfApp did not answer. It stops at the end of its time limit. Start it again.',
  noSession: 'This browser tab has no session with Start-SfApp. Start Start-SfApp again: its address works once.',
  // SF-APP-STALL-1 (review finding SR-10): another program can use the
  // address first, and then it holds the session of this run.
  launchRefused: 'Start-SfApp refused the address. Its address works once. Another program can have taken the session. Stop Start-SfApp and start it again.',
  noStore: 'This browser does not keep the session of the tab (sessionStorage). The app cannot read Start-SfApp.',
  readStopped: 'Start-SfApp stopped the read, because an owner action came first.',
  actionNoAnswer: 'Not known: Start-SfApp did not answer. The app does not know if GitHub took the write.',
};

/* SF-APP-FIRST-LOAD-1: every read that the page fetches ends, and so does
 * the load of the demo script. A read that is still running at its time
 * limit is stopped, and its answer is Not known with why
 * (CLAUDE.md hard rule 13): never a read that runs for ever behind a page that
 * says it reads. Start-SfApp stops each request at 120 seconds and answers
 * HTTP 504 (design section 11, The local server). The page waits 10 seconds
 * more, so the 504 usually comes first, and the page shows "Start-SfApp could
 * not give the snapshot. The answer was HTTP 504." Start-SfApp answers one
 * request at a time, so a request that waits behind another one can reach the
 * page's limit first; then the page shows READ_LIMIT.server. Both are Not
 * known. A node test holds the two limits in that order. */
const READ_LIMIT = {
  ms: 130 * 1000,
  server: 'Start-SfApp did not answer in 130 seconds. The app stopped the read. Start Start-SfApp again.',
  file: 'The app did not get the snapshot file in 130 seconds. The app stopped the read.',
};

/* One read, raced against READ_LIMIT. When the read ends first, its answer
 * is used and the timer is cleared. At the limit, stop (an AbortController,
 * or null) stops the fetch, and late() gives the answer: a read answer that
 * comes after it is not used. */
function withTimeLimit(read, late, stop) {
  let timer = null;
  const limit = new Promise((resolve) => {
    timer = setTimeout(() => {
      if (stop) { try { stop.abort(); } catch (e) { /* the fetch ended already */ } }
      resolve(late());
    }, READ_LIMIT.ms);
  });
  return Promise.race([read, limit]).finally(() => clearTimeout(timer));
}

/* The AbortController that stops one fetch at its time limit, or null in a
 * browser that has none: then the fetch runs on, and its answer is not used. */
function readStopper() {
  return typeof AbortController === 'function' ? new AbortController() : null;
}

/* Checks the parts of a snapshot document that the source itself reads: the
 * version first, by name, then the list of repositories. The app's own
 * readers check each part they show. noun names where the document came from. */
function checkSnapshot(doc, noun) {
  const name = noun || 'The snapshot file';
  if (!doc || typeof doc !== 'object' || Array.isArray(doc)) {
    return { ok: false, reason: name + ' is not one JSON object.' };
  }
  // Version 1 has no leftOutIssues; the page then has none to name. Versions
  // 1 and 2 have no events of a job; the page then says Not known for them.
  // Version 3 has no model of a worker, which is Not known too.
  if (![1, 2, 3, 4].includes(doc.schemaVersion)) {
    return { ok: false, reason: name + ' has schema version ' + String(doc.schemaVersion) + '. This app reads versions 1, 2, 3 and 4.' };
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
  const where = sourceKind === 'server' ? 'The snapshot from Start-SfApp' : sourceKind === 'demo' ? 'The example data of the demo' : 'The snapshot file';
  const checked = checkSnapshot(doc, where);
  if (!checked.ok) { return failedSource(checked.reason, sourceKind); }
  const text = JSON.stringify(doc);
  const copy = () => JSON.parse(text);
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

/* The demo mode (SF-APP-DEMO-1, design section 11, The demo mode). The
 * example data is the app snapshot src/app/demo/demo-snapshot.json, and the
 * page reads it from the script demo/demo-snapshot.js, which
 * tools/Update-SfAppDemo.ps1 writes from that file: a page opened as a local
 * file cannot read a JSON file, and it can load a script beside it. */
const DEMO_DATA = {
  scriptPath: 'demo/demo-snapshot.js',
  globalName: 'SF_DEMO_SNAPSHOT',
  notLoaded: 'Not known: the page could not load the example data of the demo (demo/demo-snapshot.js).',
};

/* True when the address asks for the demo: a query parameter named demo
 * (?demo, ?demo=1, ?x=1&demo). A fragment is no query. */
function demoAsked(loc) {
  const search = loc && typeof loc.search === 'string' ? loc.search : '';
  return /^\?(?:[^#]*&)?demo(?:=[^&#]*)?(?:&|#|$)/.test(search);
}

/* The demo source: the example data, from the script file beside the page.
 * The page loads the script once; a script that does not load, or holds no
 * data, makes every answer Not known. It makes no fetch, and nothing it
 * reads comes from GitHub. */
async function openDemoSource(win, doc) {
  const data = () => (win && typeof win === 'object' ? win[DEMO_DATA.globalName] : undefined);
  if (data() === undefined) {
    // SF-APP-FIRST-LOAD-1: a script that never loads ends at READ_LIMIT.
    const loaded = await withTimeLimit(new Promise((resolve) => {
      try {
        const script = doc.createElement('script');
        script.src = DEMO_DATA.scriptPath;
        script.onload = () => resolve(true);
        script.onerror = () => resolve(false);
        doc.head.appendChild(script);
      } catch (e) { resolve(false); }
    }), () => false, null);
    if (!loaded || data() === undefined) { return failedSource(DEMO_DATA.notLoaded, 'demo'); }
  }
  return snapshotSource(data(), 'demo');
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
  const get = fetchImpl || ((u, init) => fetch(u, init));
  const stop = readStopper();
  const init = { cache: 'no-store' };
  if (stop) { init.signal = stop.signal; }
  // SF-APP-FIRST-LOAD-1: the fetch and the body together end at READ_LIMIT.
  return withTimeLimit((async () => {
    let answer;
    try { answer = await get(url, init); } catch (e) { return failedSource('The app could not read the snapshot file.'); }
    if (!answer || !answer.ok) {
      return failedSource('The app could not read the snapshot file. The answer was HTTP ' + String(answer && answer.status) + '.');
    }
    let text;
    try { text = await answer.text(); } catch (e) { return failedSource('The app could not read the snapshot file.'); }
    return snapshotSourceFromText(text);
  })(), () => failedSource(READ_LIMIT.file), stop);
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

/* The launch token in the address fragment (#launch=<64 hex>), or null. A
 * browser never sends the fragment in a request. */
function launchTokenFrom(loc) {
  const m = loc && typeof loc.hash === 'string' ? /^#launch=([0-9a-f]{64})$/.exec(loc.hash) : null;
  return m ? m[1] : null;
}

/* The tab's sessionStorage, wrapped so that no read or write throws: a
 * blocked store reads as empty and a write gives false. */
function browserStore(win) {
  const store = () => { try { return win.sessionStorage; } catch (e) { return null; } };
  return {
    get(key) { try { const s = store(); return s ? s.getItem(key) : null; } catch (e) { return null; } },
    set(key, value) { try { const s = store(); if (!s) { return false; } s.setItem(key, value); return true; } catch (e) { return false; } },
  };
}

/* The session with Start-SfApp (design section 11, The local server). On the
 * first load the launch token is in the fragment: the page removes it from the
 * address bar and the history FIRST, then trades it once at api/session for
 * the session token, and keeps that in sessionStorage (one origin, so one
 * port, and one tab). A reload uses the kept token. No token is in a cookie.
 * Gives { ok, token, reason }. */
async function openServerSession(loc, hist, store, fetchImpl) {
  const launch = launchTokenFrom(loc);
  if (loc && loc.hash) {
    // The query stays: ?demo keeps a reload in the demo (SF-APP-DEMO-1).
    try { hist.replaceState(null, '', (loc.pathname || '/') + (typeof loc.search === 'string' ? loc.search : '')); } catch (e) { /* the address bar keeps it; the token still works once */ }
  }
  if (!launch) {
    let token = null;
    try { token = store.getItem(SERVER.storeKey); } catch (e) { token = null; }
    if (typeof token === 'string' && /^[0-9a-f]{64}$/.test(token)) { return { ok: true, token, reason: null }; }
    return { ok: false, token: null, reason: SERVER.noSession };
  }
  const post = fetchImpl || ((u, init) => fetch(u, init));
  const stop = readStopper();
  const init = { method: 'POST', headers: { 'X-Sf-Launch': launch }, cache: 'no-store', credentials: 'omit' };
  if (stop) { init.signal = stop.signal; }
  // SF-APP-FIRST-LOAD-1: the trade ends at READ_LIMIT. A session answer that
  // comes after the limit is not kept: the page shows Not known already.
  let late = false;
  return withTimeLimit((async () => {
    let answer;
    try { answer = await post(SERVER.sessionPath, init); } catch (e) { return { ok: false, token: null, reason: SERVER.noAnswer }; }
    if (!answer || !answer.ok) { return { ok: false, token: null, reason: SERVER.launchRefused }; }
    let doc = null;
    try { doc = JSON.parse(await answer.text()); } catch (e) { doc = null; }
    if (!doc || typeof doc !== 'object' || Array.isArray(doc) || doc.schemaVersion !== 1 ||
        typeof doc.session !== 'string' || !/^[0-9a-f]{64}$/.test(doc.session)) {
      return { ok: false, token: null, reason: SERVER.launchRefused };
    }
    if (late) { return { ok: false, token: null, reason: READ_LIMIT.server }; }
    try { store.setItem(SERVER.storeKey, doc.session); } catch (e) { return { ok: false, token: null, reason: SERVER.noStore }; }
    return { ok: true, token: doc.session, reason: null };
  })(), () => { late = true; return { ok: false, token: null, reason: READ_LIMIT.server }; }, stop);
}

/* The server source: the snapshot Start-SfApp builds fresh from GitHub. The
 * session token goes in the header X-Sf-Session; no cookie goes with it. */
async function openServerSource(session, fetchImpl) {
  if (!session || !session.ok) { return failedSource((session && session.reason) || SERVER.noSession, 'server'); }
  const get = fetchImpl || ((u, init) => fetch(u, init));
  const stop = readStopper();
  const init = { headers: { 'X-Sf-Session': session.token }, cache: 'no-store', credentials: 'omit' };
  if (stop) { init.signal = stop.signal; }
  // SF-APP-FIRST-LOAD-1: the fetch and the body together end at READ_LIMIT.
  return withTimeLimit((async () => {
    let answer;
    try { answer = await get(SERVER.snapshotPath, init); } catch (e) { return failedSource(SERVER.noAnswer, 'server'); }
    // SF-APP-ONE-JOB-1: Start-SfApp stops a read for an owner action.
    if (answer && answer.status === 503) { return failedSource(SERVER.readStopped, 'server'); }
    if (!answer || !answer.ok) {
      return failedSource('Start-SfApp could not give the snapshot. The answer was HTTP ' + String(answer && answer.status) + '.', 'server');
    }
    let text;
    try { text = await answer.text(); } catch (e) { return failedSource(SERVER.noAnswer, 'server'); }
    return snapshotSourceFromText(text, 'server');
  })(), () => failedSource(READ_LIMIT.server, 'server'), stop);
}

/* The kind of the first source the page reads: 'demo' when the address asks
 * for the demo, 'server' when Start-SfApp serves the page, 'snapshot' (the
 * file beside the page) anywhere else. openFirstSource reads by it, and the
 * page's first view says it (SF-APP-FIRST-LOAD-1): one rule, one place. */
function firstSourceKind(loc) {
  // The demo first: a demo page makes no fetch, wherever it is served.
  if (demoAsked(loc)) { return 'demo'; }
  return servedByStartSfApp(loc) ? 'server' : 'snapshot';
}

/* The first source the page reads, of the kind firstSourceKind gives. win
 * and doc are the page's window and document, for the demo source; a test
 * gives stand-ins. */
async function openFirstSource(loc, session, fetchImpl, win, doc) {
  const kind = firstSourceKind(loc);
  if (kind === 'demo') { return openDemoSource(win, doc); }
  return kind === 'server' ? openServerSource(session, fetchImpl) : openSnapshotSource('snapshot.json', fetchImpl);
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

/* Sends one owner action to Start-SfApp, with the session token in its
 * header. The answer is { result, paused, lines }. Start-SfApp refuses a
 * request (HTTP 4xx with no answer document) before any write, so that says
 * nothing was written. Anything else Start-SfApp did not say in the answer's
 * shape is Not known. An action outside the list, or with no session, is
 * never sent. */
async function sendOwnerAction(action, token, fetchImpl) {
  const notKnown = line => ({ result: 'not-known', paused: null, lines: [line] });
  if (!SERVER.actions.includes(action)) { return notKnown('Not known: the app knows no such action. It sent nothing.'); }
  if (typeof token !== 'string' || !token) { return { result: 'refused', paused: null, lines: [SERVER.noSession] }; }
  const post = fetchImpl || ((u, init) => fetch(u, init));
  const init = {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Sf-Session': token },
    body: JSON.stringify({ schemaVersion: 1, action }),
    cache: 'no-store',
    credentials: 'omit',
  };
  let answer;
  try { answer = await post(SERVER.actionPath, init); } catch (e) { return notKnown(SERVER.actionNoAnswer); }
  const status = Number(answer && answer.status);
  let doc;
  try { doc = JSON.parse(await answer.text()); } catch (e) { doc = undefined; }
  const checked = doc === undefined ? null : checkActionAnswer(doc);
  if (checked) { return checked; }
  if (doc === undefined && status >= 400 && status < 500) {
    return { result: 'refused', paused: null, lines: ['Start-SfApp refused the request (HTTP ' + status + '). It wrote nothing.'] };
  }
  return notKnown('Not known: Start-SfApp gave an answer the app cannot read. The answer was HTTP ' + String(answer && answer.status) + '.');
}