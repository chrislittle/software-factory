/* SF-APP-MOCKUP-1, review round 1: the findings of the independent review,
 * on the five pages of SF-APP-DESIGN-A-1.
 *
 * - A closed issue leaves Jobs, the Backlog, Your actions, Problems and every
 *   open count, and shows in History with its last labels as history
 *   (measured in factory-sandbox: closed job tickets kept their labels).
 * - Text from GitHub never reaches the page unescaped, on any page.
 * - The message after the pause answer has Close and Escape (hard rule 10).
 * - The job view says only what was read about pull requests.
 * - The details of a job: Where, Builder, CI runners and the item file.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, modelOf: fullModel, test, eq, ok, run, REPO } = require('./_harness');

const PAGE = 'src/app/index.html';
const SAMPLE = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-snapshot.json'), 'utf8'));
const REGISTRY = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/work-types.json'), 'utf8'));
const app = liftPage(PAGE).app;
const modelOf = (entry, extra) => fullModel(app, entry, extra);
const idsOf = groups => groups.flatMap(g => g.rows.map(r => r.id));

function repo(withRegistry) {
  const e = JSON.parse(JSON.stringify(SAMPLE.repositories[0]));
  if (withRegistry) {
    e.reads.registry = { result: 'ok', readAt: '2026-11-28T12:00:07Z', reason: null };
    e.registry = { result: 'ok', document: JSON.parse(JSON.stringify(REGISTRY)), reason: null };
  }
  return e;
}
/* A closed issue that still carries the labels of a live job: measured in
 * factory-sandbox (a closed job ticket kept factory:building and
 * factory:needs-owner; the coordinator steps no closed job). */
function withClosedLiveJob() {
  const entry = repo(true);
  entry.jobs.push({
    issue: 90, title: 'A closed probe job ticket', link: 'https://github.com/contoso/target/issues/90', open: false,
    labels: ['factory:building', 'factory:needs-owner', 'worker:claude-code-pc-builder', 'round:2'], updatedAt: '2026-11-28T06:00:00Z',
    status: { result: 'not-known', document: null, reason: 'Not known: no status comment.', commentLink: null, updatedAt: null }
  });
  entry.jobs.push({
    issue: 91, title: 'A closed job ticket with two state labels', link: 'https://github.com/contoso/target/issues/91', open: false,
    labels: ['factory:ready', 'factory:ci'], updatedAt: '2026-11-28T05:00:00Z',
    status: { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null }
  });
  return entry;
}

test('a closed issue leaves Jobs, the Backlog, Your actions, Problems and every open count', () => {
  const entry = withClosedLiveJob(), m = modelOf(entry), board = m.board;
  eq(board.jobs.find(x => x.issue === 90).open, false, 'the job view carries open from the snapshot');
  eq(board.jobs.find(x => x.issue === 42).open, true, 'and an open one');
  for (const place of ['jobs', 'backlog']) {
    const ids = idsOf(app.groupsOf(place, m));
    ok(ids.length > 1, place + ' has rows');
    eq(ids.filter(x => /90|91/.test(x)), [], place + ' has no closed issue');
    eq(ids, idsOf(app.groupsOf(place, modelOf(repo(true)))), place + ' is the same as without them');
  }
  eq(m.lists.actions.map(a => a.issue), [44], 'Your actions: the closed job does not wait');
  eq(m.lists.problems.some(p => p.issue === 90 || p.issue === 91), false, 'Problems: no closed job');
  const counts = Object.fromEntries([...app.activityPage(m).matchAll(/<dt>([^<]*)<\/dt><dd>(\d+)<\/dd>/g)].map(x => [x[1], Number(x[2])]));
  eq(counts, { Open: 6, 'Waits for you': 1, Merged: 1, Stopped: 1, Closed: 2 }, 'Activity: each count');
  // Re-review: Work types counted the closed issue as an open job of
  // claude-code-pc-builder (measured in factory-sandbox: 2 instead of 1).
  const running = () => app.workTypeRows(entry, app.boardOf(entry)).groups.find(g => g.key === 'builder').rows.find(r => r.key === 'claude-code-pc-builder').running;
  eq(running(), 0, 'Work types: the closed job is not an open job of its work type');
  entry.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  eq(running(), 1, 'Work types: an open job counts');
});

test('a closed issue is in History, closed, with its last labels as history', () => {
  const entry = withClosedLiveJob();
  const board = app.boardOf(entry);
  eq(app.historyRows(board).map(r => [r.issue, r.result]), [[91, 'Closed'], [90, 'Closed'], [48, 'Stopped'], [43, 'Merged']], 'closed issues, newest first');
  const groups = app.historyGroups(modelOf(entry));
  eq(groups.map(g => [g.title, g.rows.map(r => r.id)]), [['All jobs', ['activity']], ['Today', ['43']], ['Stopped', ['48']], ['Closed', ['91', '90']]], 'the groups');
  eq(groups[3].rows.map(r => r.small), ['Last labels: Not known', 'Last labels: Building, waits for the owner'], 'the last state, said as history; two state labels are Not known');
  const html = app.detailHTML('history', '90', modelOf(entry, { details: true }));
  ok(html.includes('<span class="state">Closed</span>'), 'the job view says closed');
  ok(html.includes('The issue is closed. Its labels are from before it closed.'), 'and why the labels are old');
  ok(html.includes('Last labels: Building, waits for the owner.'), 'and the labels');
  eq(html.includes('Your action'), false, 'no Your action for a closed issue');
});

test('text from GitHub never reaches the page unescaped, on any page or in the search', () => {
  const hostile = '<img src=x onerror=alert(1)>"\'</script><b>x';
  const entry = repo(true);
  for (const j of entry.jobs) { j.title = hostile + j.issue; if (j.status.document) { j.status.document.reason = hostile; j.status.document.item = hostile; } }
  for (const p of entry.pullRequests) { p.title = hostile; }
  entry.jobs.find(j => j.issue === 44).labels.push('risk:' + hostile);
  const board = app.boardOf(entry);
  const parts = [];
  for (const details of [false, true]) {
    for (const p of global.PLACES) {
      const m = modelOf(entry, { details, type: 'claude-code-pc-builder' }), groups = app.groupsOf(p.key, m);
      parts.push(app.listHTML(groups, null, 50));
      for (const id of idsOf(groups)) { parts.push(app.detailHTML(p.key, id, m)); }
    }
    for (const v of board.jobs) { const e = app.historyOf(v, entry, 0)[0]; parts.push(app.jobPage(v, modelOf(entry, { details, event: e ? [app.eventKey(e)] : [] }))); }
  }
  const search = app.searchHTML(app.searchJobs(board, 'img', entry), hostile, false, false, app.searchFacts(board, entry, hostile), modelOf(entry), null, 50);
  parts.push(search);
  ok(parts.length > 40, 'the parts were painted: ' + parts.length);
  const html = parts.join('\n');
  ok(html.includes('&lt;img src=x onerror=alert(1)&gt;'), 'the hostile text is on screen, as text');
  ok(search.includes('&lt;img'), 'the search shows it as text');
  eq(/<img|<\/script>|<b>x/i.test(html), false, 'no tag from GitHub text');
});

test('the message after the pause answer has Close, and Escape closes it', () => {
  eq(global.PARTS.toast.button, 'Close', 'the message only shows information');
  ok(/<button[^>]*data-close="toast"[^>]*>Close<\/button>/.test(app.toastHTML('The pause: On.')), 'the Close button');
  ok(app.toastHTML('x').includes('data-part="toast"'), 'the message is a part');
  eq(app.keyAction(['pause', 'toast'], 'Escape'), 'toast', 'Escape closes the message first');
});

test('the job view says only what was read about pull requests', () => {
  const entry = repo(true);
  entry.pullRequests = entry.pullRequests.filter(p => p.number !== 51);
  const v = app.boardOf(entry).jobs.find(x => x.issue === 43);
  const body = app.jobPage(v, modelOf(entry, { details: true }));
  // The snapshot names pull request 51 as the job's, and does not hold it.
  ok(body.includes('The pull request of this job is Not known.'), 'Not known');
  eq(body.includes('No pull request comes from the branch of this job.'), false, 'never a claim that no pull request exists');
});

// SF-APP-DESIGN-A-1, the owner's decision of 2026-12-31: Where and the item
// file are gone. The title has the state and the item ID.
test('the details of a job have Builder and CI runners, and the title has the state and the item', () => {
  const entry = repo(true);
  entry.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  const m = modelOf(entry, { details: true }), body = app.detailHTML('jobs', '47', m), other = app.detailHTML('jobs', '42', m);
  ok(body.includes('<dt>Builder</dt><dd>Claude Code builder on the PC</dd>'), 'Builder');
  ok(body.includes('<dt>CI runners</dt><dd>Standard GitHub-hosted runners</dd>'), 'CI runners from the registry, with the name of GitHub');
  ok(other.includes('<dt>CI runners</dt><dd>Not known, fixed</dd>'), 'fixed, from the status comment; the kind is Not known, because the registry does not hold this work type');
  ok(/<span class="state">Security pass<\/span><span>Job 42<\/span><span>SF-DEMO-1<\/span>/.test(other), 'the state, the job and the item ID from the status comment');
});

test('the foot of the list has the age of the read, and the pause only when it is On or Not known', () => {
  const foot = extra => app.footHTML(modelOf(repo(true), extra)).replace(/<[^>]*>/g, '');
  ok(foot().endsWith('Pause: Not known. Not read yet.'), foot());
  ok(/Pause: On/.test(foot({ paused: true })) && !/Pause/.test(foot({ paused: false })), 'On, and Off');
  ok(app.footHTML(modelOf(repo(true))).includes('title="The read of GitHub started at 2026-11-28 12:00 UTC"'), 'the time of the read');
  ok(foot({ sourceKind: 'server', now: Date.parse(repo(true).readAt) + 65000 }).includes('Last read 65 seconds ago'), 'the age of a read of Start-SfApp');
  ok(app.footHTML(fullModel(app, null)).includes('Last read: Not known.'), 'no read');
});

run('app review 1');
