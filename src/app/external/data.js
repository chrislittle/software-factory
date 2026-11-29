/* The Software Factory app's one data interface (SF-APP-1, design section 11).
 *
 * CLAUDE.md hard rule 2: every read the app makes that leaves the page lives
 * in this folder, so the rest of the app is plain functions that tests can
 * drive. The app writes nothing in this slice (SF-APP-ACTIONS-1 adds the
 * owner's actions).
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
 * Two sources:
 * - snapshot: a document that tools/Export-SfAppSnapshot.ps1 wrote, read from
 *   a file published beside the page or opened by the owner;
 * - live: GitHub itself. How an installed Claude desktop artifact reads
 *   GitHub is not proven yet (SF-APP-PROBE-1), so this source answers Not
 *   known for everything and says why.
 */
'use strict';

const LIVE = {
  reason: 'The app cannot read GitHub yet. SF-APP-PROBE-1 proves how.',
};

/* Checks the parts of a snapshot document that the source itself reads: the
 * version first, by name, then the list of repositories. The app's own
 * readers check each part they show. */
function checkSnapshot(doc) {
  if (!doc || typeof doc !== 'object' || Array.isArray(doc)) {
    return { ok: false, reason: 'The snapshot file is not one JSON object.' };
  }
  if (doc.schemaVersion !== 1) {
    return { ok: false, reason: 'The snapshot file has schema version ' + String(doc.schemaVersion) + '. This app reads version 1.' };
  }
  if (!Array.isArray(doc.repositories)) {
    return { ok: false, reason: 'The snapshot file has no list of repositories.' };
  }
  for (const entry of doc.repositories) {
    if (!entry || typeof entry !== 'object' || typeof entry.repository !== 'string' || !entry.repository) {
      return { ok: false, reason: 'The snapshot file has a repository entry with no name.' };
    }
  }
  return { ok: true, reason: null };
}

/* A source that could not read anything: every answer is Not known. */
function failedSource(reason) {
  return {
    kind: 'snapshot',
    async listRepositories() { return { result: 'not-known', reason, repositories: [] }; },
    async readRepository() { return { result: 'not-known', reason, repository: null }; },
  };
}

/* The snapshot source over one parsed document. Each answer is a copy, so
 * nothing the app does can change what was read. */
function snapshotSource(doc) {
  const checked = checkSnapshot(doc);
  if (!checked.ok) { return failedSource(checked.reason); }
  const text = JSON.stringify(doc);
  const copy = () => JSON.parse(text);
  return {
    kind: 'snapshot',
    async listRepositories() {
      return { result: 'ok', reason: null, repositories: copy().repositories.map(r => r.repository) };
    },
    async readRepository(name) {
      const entry = copy().repositories.find(r => r.repository === name);
      if (!entry) {
        return { result: 'not-known', reason: 'The snapshot file holds no repository ' + String(name) + '.', repository: null };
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

/* The snapshot source from the text of a snapshot file. */
async function snapshotSourceFromText(text) {
  let doc;
  try { doc = JSON.parse(text); } catch (e) { return failedSource('The snapshot file is not valid JSON.'); }
  return snapshotSource(doc);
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
