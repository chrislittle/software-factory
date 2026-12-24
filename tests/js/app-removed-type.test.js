/* SF-REGISTRY-REMOVE-1: a job runs on a work type that is not a builder in
 * the registry (design section 7, A work type taken out of the registry while
 * its jobs run). The free places of a shared limit are then Not known, and
 * the Live view draws no slots for it. One fixture holds builderLimit and the
 * module's Get-SfWorkTypeRoom (tests/unit/RegistryRemovedType.Tests.ps1) to
 * one rule: tests/fixtures/shared-limit-room.json.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, test, eq, ok, run, REPO } = require('./_harness');

const app = liftPage('src/app/index.html').app;
const read = f => JSON.parse(fs.readFileSync(path.join(REPO, f), 'utf8'));
const CASES = read('tests/fixtures/shared-limit-room.json').cases;
const REGISTRY = read('schemas/samples/work-types.json');
const SAMPLE = read('schemas/samples/app-snapshot.json');
const NOT_KNOWN = 'Slots in use: Not known. A job runs on a work type that is not a builder in the registry.';

/* The labels of each job ticket of a case: its issues, or its running jobs,
 * each at Building. */
function labelsOf(c) {
  if (c.issues) { return c.issues; }
  return [].concat(...Object.keys(c.running).map(k => Array.from({ length: c.running[k] }, () => ['factory:building', 'worker:' + k, 'round:1'])));
}

/* The sample's first repository with the registry sample and only the jobs of
 * the case. */
function entryOf(c) {
  const { workType, limitOf: limit } = c;
  const e = JSON.parse(JSON.stringify(SAMPLE.repositories[0]));
  const doc = JSON.parse(JSON.stringify(REGISTRY));
  if (limit) { doc.workTypes.find(t => t.key === workType).limit = limit; }
  e.reads.registry = { result: 'ok', readAt: '2026-11-28T12:00:07Z', reason: null };
  e.registry = { result: 'ok', document: doc, reason: null };
  const base = e.jobs.find(j => j.issue === 47);
  e.jobs = [];
  for (const labels of labelsOf(c)) {
    const j = JSON.parse(JSON.stringify(base));
    j.issue = 100 + e.jobs.length;
    j.labels = labels.slice();
    e.jobs.push(j);
  }
  return e;
}

test('the fixture holds each answer', () => {
  eq([...new Set(CASES.map(c => c.room))].sort(), ['full', 'not-known', 'room'], 'the answers');
});

for (const c of CASES) {
  test('the slots of a builder: ' + c.name, () => {
    const e = entryOf(c);
    const r = app.builderLimit(app.registryOf(e), c.workType, app.boardOf(e));
    if (c.running) { eq(r.running, c.running[c.workType] || 0, 'its own running jobs'); }
    if (c.room === 'not-known') {
      eq(r.pips, null, 'no slots are drawn');
      ok(r.limit.startsWith('At most 4 at once'), 'the limit itself is known');
      ok(r.limit.endsWith(NOT_KNOWN), 'the words say Not known: ' + r.limit);
      return;
    }
    eq(r.limit.includes('Not known'), false, 'nothing is Not known');
    eq(r.pips === null ? null : r.pips.used, c.inUse, 'the slots in use');
    if (r.pips) { eq(r.pips.used >= r.pips.max, c.room === 'full', 'full or not'); }
  });
}

test('the Live view shows the words and no slots', () => {
  const e = entryOf({ running: { 'claude-code-pc-builder': 1, 'old-pc-builder': 1 } });
  const all = { workType: 'all', show: 'all', q: '' };
  const st = [].concat(...app.liveStages(app.boardOf(e), e, all).map(s => s.stations)).find(s => s.key === 'building:claude-code-pc-builder');
  const html = app.stationHTML(st);
  ok(html.includes(NOT_KNOWN), 'the words');
  eq(html.includes('class="pips"'), false, 'no slots');
});

test('a closed job ticket uses no slot, and a job with no work type label counts by its status', () => {
  const e = entryOf({ issues: [['factory:building', 'worker:old-pc-builder', 'round:1'], ['factory:building', 'round:1']] });
  e.jobs[0].open = false;
  e.jobs[1].status.result = 'ok';
  e.jobs[1].status.document = Object.assign({}, SAMPLE.repositories[0].jobs[0].status.document, { workType: 'claude-code-pc-builder' });
  eq(app.builderLimit(app.registryOf(e), 'claude-code-pc-builder', app.boardOf(e)).pips, { max: 4, used: 1 }, 'one slot');
});

run('app removed work type');
