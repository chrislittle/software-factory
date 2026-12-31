/* SF-APP-1: the app's one data interface (src/app/external/data.js).
 *
 * The whole app reads through one source with two methods,
 * listRepositories() and readRepository(name). The snapshot source reads an
 * app-snapshot document; the live source cannot read GitHub yet, so it gives
 * Not known for everything, with why (CLAUDE.md hard rule 13). A file that
 * could not be read, or has another schema version, is Not known too: never
 * an empty list.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftAll, liftConst, test, eq, ok, run, REPO } = require('./_harness');

const DATA = 'src/app/external/data.js';
const SAMPLE_TEXT = fs.readFileSync(path.join(REPO, 'schemas/samples/app-snapshot.json'), 'utf8');
global.LIVE = liftConst(DATA, 'LIVE');
// SF-APP-FIRST-LOAD-1: every read of data.js ends at READ_LIMIT.
global.READ_LIMIT = liftConst(DATA, 'READ_LIMIT');
const data = liftAll(DATA, ['withTimeLimit', 'readStopper', 'checkSnapshot', 'snapshotSource', 'liveSource', 'failedSource', 'snapshotSourceFromText', 'openSnapshotSource']);

test('the live source says why it reads nothing', async () => {
  eq(global.LIVE.reason, 'The app cannot read GitHub yet. SF-APP-PROBE-1 proves how.', 'the reason');
  const live = data.liveSource();
  eq(live.kind, 'live', 'kind');
  const list = await live.listRepositories();
  eq(list, { result: 'not-known', reason: global.LIVE.reason, repositories: [] }, 'list');
  eq(await live.readRepository('contoso/target'), { result: 'not-known', reason: global.LIVE.reason, repository: null }, 'read');
});

test('the snapshot source lists the sample repositories', async () => {
  const src = await data.snapshotSourceFromText(SAMPLE_TEXT);
  eq(src.kind, 'snapshot', 'kind');
  eq(await src.listRepositories(), { result: 'ok', reason: null, repositories: ['contoso/target', 'contoso/second-target'] }, 'list');
  const read = await src.readRepository('contoso/target');
  eq(read.result, 'ok', 'result');
  eq(read.repository.jobs.length, 8, 'the sample jobs');
});

test('a repository the snapshot does not hold is Not known', async () => {
  const src = await data.snapshotSourceFromText(SAMPLE_TEXT);
  eq(await src.readRepository('contoso/other'), { result: 'not-known', reason: 'The snapshot file holds no repository contoso/other.', repository: null }, 'read');
});

test('a snapshot file that is not JSON is Not known', async () => {
  const src = await data.snapshotSourceFromText('{ not json');
  const list = await src.listRepositories();
  eq(list.result, 'not-known', 'result');
  eq(list.reason, 'The snapshot file is not valid JSON.', 'reason');
  eq((await src.readRepository('contoso/target')).result, 'not-known', 'a read too');
});

test('a snapshot of another schema version is Not known, by name', async () => {
  const doc = JSON.parse(SAMPLE_TEXT);
  doc.schemaVersion = 5;
  const list = await (await data.snapshotSourceFromText(JSON.stringify(doc))).listRepositories();
  eq(list.reason, 'The snapshot file has schema version 5. This app reads versions 1, 2, 3 and 4.', 'reason');
  for (const v of [0, '2', null]) { eq(data.checkSnapshot({ schemaVersion: v, repositories: [] }).ok, false, 'version ' + v); }
});

test('SF-CONTROL-ISSUE-JOBS-1: a version 1 snapshot is still read, as an older tool wrote it', async () => {
  const doc = JSON.parse(SAMPLE_TEXT);
  eq(doc.schemaVersion, 4, 'the sample is the new version');
  doc.schemaVersion = 1;
  for (const r of doc.repositories) { delete r.leftOutIssues; }
  const read = await (await data.snapshotSourceFromText(JSON.stringify(doc))).readRepository('contoso/target');
  eq(read.result, 'ok', 'result');
  eq(read.repository.jobs.length, 8, 'its jobs');
});

test('SF-MODEL-NEWEST-1: a snapshot of each version that a tool wrote is read', () => {
  for (const v of [1, 2, 3, 4]) { eq(data.checkSnapshot({ schemaVersion: v, repositories: [] }).ok, true, 'version ' + v); }
});

test('a snapshot with no repository list, or a bad entry, is Not known', () => {
  eq(data.checkSnapshot({ schemaVersion: 2 }).ok, false, 'no list');
  eq(data.checkSnapshot({ schemaVersion: 2, repositories: [{}] }).ok, false, 'an entry with no name');
  eq(data.checkSnapshot(null).ok, false, 'null');
  eq(data.checkSnapshot({ schemaVersion: 2, repositories: [] }).ok, true, 'an empty list is a list');
});

// SF-JSON-LIST-READ-1: a list with one snapshot in it is not that snapshot.
test('a list with one snapshot in it is Not known', async () => {
  const src = await data.snapshotSourceFromText('[' + SAMPLE_TEXT + ']');
  eq(await src.listRepositories(), { result: 'not-known', reason: 'The snapshot file is not one JSON object.', repositories: [] }, 'list');
  eq((await src.readRepository('contoso/target')).result, 'not-known', 'a read too');
});

test('a fetch that fails is Not known with the HTTP status', async () => {
  const src = await data.openSnapshotSource('snapshot.json', async () => ({ ok: false, status: 404, text: async () => '' }));
  const list = await src.listRepositories();
  eq(list.result, 'not-known', 'result');
  eq(list.reason, 'The app could not read the snapshot file. The answer was HTTP 404.', 'reason');
});

test('a fetch that throws is Not known', async () => {
  const src = await data.openSnapshotSource('snapshot.json', async () => { throw new Error('offline'); });
  eq((await src.listRepositories()).reason, 'The app could not read the snapshot file.', 'reason');
});

test('a fetch that works gives the snapshot source', async () => {
  let asked = null;
  const src = await data.openSnapshotSource('snapshot.json', async (url) => { asked = url; return { ok: true, status: 200, text: async () => SAMPLE_TEXT }; });
  eq(asked, 'snapshot.json', 'the file it asked for');
  eq((await src.listRepositories()).repositories.length, 2, 'repositories');
});

test('a source hands out copies, so the app cannot change what it read', async () => {
  const src = await data.snapshotSourceFromText(SAMPLE_TEXT);
  const first = await src.readRepository('contoso/target');
  first.repository.jobs.length = 0;
  eq((await src.readRepository('contoso/target')).repository.jobs.length, 8, 'a second read');
});

run('app data');
