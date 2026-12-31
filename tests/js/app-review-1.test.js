/* SF-APP-MOCKUP-1, review round 1: the findings of the independent review
 * and the gaps from the mock-up that the snapshot can fill.
 *
 * - A closed issue leaves the Live view, Your actions, Problems and every
 *   open count, and shows in History with its last labels as history
 *   (measured in factory-sandbox: closed job tickets kept their labels).
 * - Text from GitHub never reaches the page unescaped, on any screen.
 * - The message after the pause answer has Close and Escape (hard rule 10).
 * - The job panel says only what was read about pull requests.
 * - Stations: Jobs at Build and the limit line; the filter bar: View, Builder,
 *   Version; the job panel: Where, Builder, CI runners and the Backlog file
 *   tab; the status bar: main and connections.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, test, eq, ok, run, REPO } = require('./_harness');

const PAGE = 'src/app/index.html';
const SAMPLE = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-snapshot.json'), 'utf8'));
const REGISTRY = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/work-types.json'), 'utf8'));
const app = liftPage(PAGE).app;
const ALL = { workType: 'all', show: 'all', q: '' };
const issuesOf = list => list.map(v => v.issue);

function repo(withRegistry) {
  const e = JSON.parse(JSON.stringify(SAMPLE.repositories[0]));
  if (withRegistry) {
    e.reads.registry = { result: 'ok', readAt: '2026-11-28T12:00:07Z', reason: null };
    e.registry = { result: 'ok', document: JSON.parse(JSON.stringify(REGISTRY)), reason: null };
  }
  return e;
}
function stationOf(stages, key) {
  for (const s of stages) { for (const st of s.stations) { if (st.key === key) { return st; } } }
  return null;
}
function modelOf(entry, board, extra) {
  const lists = { known: board.known, actions: board.known ? app.actionsOf(board) : [], problems: app.problemsOf(board, entry),
    activity: board.known ? app.activityOf(entry) : [] };
  return Object.assign({
    entry, board, lists, sourceKind: 'snapshot', list: null, now: Date.parse('2026-11-28T12:30:00Z'),
    filter: { workType: 'all', show: 'all', q: '' }, arrange: 'stage', tab: 'actions', wide: true,
    tables: { backlog: { tab: 'all', sort: 'issue', dir: -1, page: 0, per: 25, q: '' }, history: { sort: 'issue', dir: -1, page: 0, per: 25, q: '' } },
  }, extra || {});
}

/* A closed issue that still carries the labels of a live job: measured in
 * factory-sandbox (a closed job ticket kept factory:building and
 * factory:needs-owner; the coordinator does not read closed issues). */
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

test('a closed issue leaves the Live view, Your actions, Problems and every open count', () => {
  const entry = withClosedLiveJob();
  const board = app.boardOf(entry);
  eq(board.jobs.find(x => x.issue === 90).open, false, 'the job view carries open from the snapshot');
  eq(board.jobs.find(x => x.issue === 42).open, true, 'and an open one');
  const stages = app.liveStages(board, entry, ALL);
  const live = [].concat(...stages.map(s => [].concat(...s.stations.map(st => issuesOf(st.jobs)))));
  eq(live.includes(90) || live.includes(91), false, 'neither closed issue is on a station');
  eq(issuesOf(stationOf(stages, 'not-known').jobs), [46], 'the Not known stage holds only the open job 46');
  eq(issuesOf(stationOf(stages, 'merged').jobs), [43], 'a closed merged job is still under Merged');
  eq(app.actionsOf(board).map(a => a.issue), [44], 'Your actions: the closed job does not wait');
  eq(app.problemsOf(board, entry).some(p => p.issue === 90 || p.issue === 91), false, 'Problems: no closed job');
  eq(app.navCounts(board, entry).live, 6, 'the open count is the same as without them');
  eq(app.returnCounts(board).sentBack, 2, 'the sent back count leaves the closed job out');
  const places = app.placesOf(board, entry, ALL);
  eq([].concat(...places.map(c => [].concat(...c.stations.map(s => issuesOf(s.jobs))))).some(n => n === 90 || n === 91), false, 'in no place');
  const tabs = Object.fromEntries(app.backlogTabsOf(board).map(t => [t.key, t.count]));
  eq([tabs['in-job'], tabs['not-known'], tabs.closed, tabs.all], [3, 1, 4, 10], 'Backlog: the closed issues are under Closed');
  eq(app.backlogRows(board, 'in-job').map(v => v.issue).sort(), [42, 44, 47], 'not In a job');
  eq(app.backlogRows(board, 'closed').map(v => v.issue).sort(), [43, 48, 90, 91], 'but Closed');
  const trends = app.sTrends(modelOf(entry, board));
  ok(trends.includes('<b>6</b><span>Open job tickets now</span>'), 'Trends: 6 open');
  ok(trends.includes('<b>1</b><span>Waits for you now</span>'), 'Trends: 1 waits');
  ok(app.liveHTML(board, { entry, filter: ALL }).indexOf('data-issue="90"') < 0, 'the Live view paints no token for it');
  // Re-review: Work types and Compute counted the closed issue as an open job
  // of claude-code-pc-builder (measured in factory-sandbox: 2 instead of 1).
  const wt = app.workTypeRows(entry, board).groups.find(g => g.key === 'builder').rows.find(r => r.key === 'claude-code-pc-builder');
  eq(wt.running, 0, 'Work types: the closed job is not an open job of its work type');
  const cp = app.computeRows(entry, board).places.find(p => p.key === 'pc').rows.find(r => r.key === 'claude-code-pc-builder');
  eq(cp.running, 0, 'Compute: the same');
  entry.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  const b2 = app.boardOf(entry);
  eq(app.workTypeRows(entry, b2).groups.find(g => g.key === 'builder').rows.find(r => r.key === 'claude-code-pc-builder').running, 1, 'Work types: an open job counts');
  eq(app.computeRows(entry, b2).places.find(p => p.key === 'pc').rows.find(r => r.key === 'claude-code-pc-builder').running, 1, 'Compute: an open job counts');
});

test('a closed issue is in History, closed, with its last labels as history', () => {
  const entry = withClosedLiveJob();
  const board = app.boardOf(entry);
  eq(app.historyRows(board).map(r => [r.issue, r.result]), [[91, 'Closed'], [90, 'Closed'], [48, 'Stopped'], [43, 'Merged']], 'closed issues, newest first');
  const html = app.sHistory(modelOf(entry, board));
  ok(html.includes('Last labels: Building, waits for the owner'), 'the last state, said as history');
  ok(html.includes('Last labels: Not known'), 'two state labels: the last state is Not known');
  // Measured in factory-sandbox: the summary counted the closed issues as stopped.
  ok(html.includes('Each job that ended. 4 jobs: 1 merged, 1 stopped, 2 closed.'), 'the summary counts each result');
  const st = { name: 'x', sub: 'y', jobs: [], total: 0, hidden: 0, more: 0, running: 1, limit: 'z', pips: { max: 4, used: 1 }, extra: null };
  ok(app.stationHTML(st).includes('1 of the 4 slots is in use.'), 'one slot is');
  ok(app.stationHTML(Object.assign({}, st, { pips: { max: 4, used: 2 } })).includes('2 of the 4 slots are in use.'), 'two slots are');
  const v = board.jobs.find(x => x.issue === 90);
  ok(app.stagePill(v).includes('Closed'), 'the job panel says closed');
  ok(app.jobDrawerBody(v, entry, 'overview').includes('The issue is closed. Its labels are from before it closed.'), 'and why the labels are old');
  eq(app.jobDrawerBody(v, entry, 'overview').includes('Your action'), false, 'no Your action for a closed issue');
});

test('text from GitHub never reaches the page unescaped, on any screen, panel or search', () => {
  const hostile = '<img src=x onerror=alert(1)>"\'</script><b>x';
  const entry = repo(true);
  for (const j of entry.jobs) { j.title = hostile + j.issue; if (j.status.document) { j.status.document.reason = hostile; j.status.document.item = hostile; } }
  for (const p of entry.pullRequests) { p.title = hostile; }
  entry.jobs.find(j => j.issue === 44).labels.push('risk:' + hostile);
  const board = app.boardOf(entry);
  const parts = [];
  for (const s of global.SCREENS.filter(x => x.key)) {
    for (const wide of [true, false]) {
      for (const tab of ['actions', 'problems', 'activity', 'flow']) { parts.push(app.screenHTML(s.key, modelOf(entry, board, { wide, tab }))); }
    }
  }
  parts.push(app.liveHTML(board, { entry, filter: ALL, arrange: 'place' }));
  parts.push(app.searchHTML(app.searchJobs(board, 'img'), hostile));
  for (const v of board.jobs) {
    for (const tab of ['overview', 'issue', 'file']) { parts.push(app.drawerHTML('job', v.title, 'Job', app.jobDrawerBody(v, entry, tab), app.stagePill(v))); }
  }
  const html = parts.join('\n');
  ok(html.includes('&lt;img src=x onerror=alert(1)&gt;'), 'the hostile text is on screen, as text');
  ok(app.searchHTML(app.searchJobs(board, 'img'), hostile).includes('&lt;img'), 'the search shows it as text');
  eq(/<img|<\/script>|<b>x/i.test(html), false, 'no tag from GitHub text');
});

test('the message after the pause answer has Close, and Escape closes it', () => {
  eq(global.PARTS.toast.button, 'Close', 'the message only shows information');
  ok(/<button[^>]*data-close="toast"[^>]*>Close<\/button>/.test(app.toastHTML('The pause: On.')), 'the Close button');
  ok(app.toastHTML('x').includes('data-part="toast"'), 'the message is a part');
  eq(app.keyAction(['pause', 'toast'], 'Escape'), 'toast', 'Escape closes the message first');
});

test('the job panel says only what was read about pull requests', () => {
  const entry = repo(true);
  entry.pullRequests = entry.pullRequests.filter(p => p.number !== 51);
  const v = app.boardOf(entry).jobs.find(x => x.issue === 43);
  const body = app.jobDrawerBody(v, entry, 'overview');
  // The snapshot names pull request 51 as the job's, and does not hold it.
  ok(body.includes('The app does not know the pull request of this job.'), 'Not known');
  eq(body.includes('No pull request comes from the branch of this job.'), false, 'never a claim that no pull request exists');
});

test('a Build station says how many run now, and its limit from the registry', () => {
  const entry = repo(true);
  entry.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  // Job 46 has two state labels, one of them Building, and a work type that
  // the registry does not hold. It makes the slots Not known
  // (SF-REGISTRY-REMOVE-1; app-removed-type.test.js holds that case).
  entry.jobs = entry.jobs.filter(j => j.issue !== 46);
  const stages = app.liveStages(app.boardOf(entry), entry, ALL);
  const st = stationOf(stages, 'building:claude-code-pc-builder');
  eq(st.running, 1, 'one open job builds');
  eq(st.limit, 'At most 4 at once, shared by the group pc. Each PC builder runs the full suite on the owner\'s PC. At most 2 suites run at once.', 'the limit line');
  eq(st.pips, { max: 4, used: 1 }, 'the shared slots: 1 of 4 in use across the group');
  ok(app.stationHTML(st).includes('Jobs at Build: 1'), 'on screen');
  const cli = stationOf(stages, 'building:copilot-cli-pc-builder');
  eq(cli.pips, { max: 4, used: 1 }, 'the other builder of the group shows the same shared slots');
  eq(cli.running, 0, 'but runs nothing itself');
  const bare = repo(false);
  bare.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  const st2 = stationOf(app.liveStages(app.boardOf(bare), bare, ALL), 'building:claude-code-pc-builder');
  eq(st2.limit, 'Limit: Not known. The app did not read the work-type registry.', 'no registry: the limit is Not known');
  eq(st2.pips, null, 'and no slots are drawn');
  ok(app.stationHTML(stationOf(stages, 'ci')).includes(app.esc(global.NOT_KNOWN_YET.machines)), 'CI: the runner machines are Not known yet');
});

test('the filter bar has the mock-up\'s View and Builder, and Version as Not known yet', () => {
  const entry = repo(true);
  const html = app.filterBarHTML(app.boardOf(entry), entry, ALL, 'stage');
  ok(/<label[^>]*for="lv-view"[^>]*>View<\/label>/.test(html), 'View');
  ok(/<label[^>]*for="lv-b"[^>]*>Builder<\/label>/.test(html), 'Builder');
  ok(/<select[^>]*id="lv-v"[^>]*disabled/.test(html), 'Version is there, disabled');
  eq(app.viewFilter('problems'), { workType: 'all', show: 'problems', q: '' }, 'a view sets the filters');
  eq(app.viewOf({ workType: 'all', show: 'risk', q: '' }), 'risk', 'the filters name their view');
  eq(app.viewOf({ workType: 'x', show: 'all', q: '' }), 'custom', 'filters that no view holds');
  ok(html.includes('<option value="all" selected>All jobs</option>'), 'the view of no filter');
  ok(app.filterBarHTML(app.boardOf(entry), entry, { workType: 'x', show: 'all', q: '' }, 'stage').includes('<option value="custom" selected>Not saved</option>'), 'filters of no view');
});

test('the job panel has Where, Builder and CI runners, and a Backlog file tab', () => {
  const entry = repo(true);
  entry.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  const board = app.boardOf(entry);
  const body = app.jobDrawerBody(board.jobs.find(x => x.issue === 47), entry, 'overview');
  ok(body.includes('<dt>Where</dt><dd>Build: Claude Code builder on the PC</dd>'), 'Where');
  // SF-APP-HONEST-1: the model has a row of its own that says the factory
  // does not use it yet; behind the builder's name it read as the model that runs.
  ok(body.includes('<dt>Builder</dt><dd>Claude Code builder on the PC</dd>'), 'Builder');
  ok(body.includes('<dt>Model</dt><dd>Claude Opus 5.6<br><span class="note">Not used by the factory yet'), 'Model');
  ok(body.includes('<dt>CI runners</dt><dd>ubuntu-latest</dd>'), 'CI runners from the registry');
  const v42 = board.jobs.find(x => x.issue === 42);
  ok(app.jobDrawerBody(v42, entry, 'overview').includes('<dt>CI runners</dt><dd>Fixed CI runners</dd>'), 'CI runners from the status comment');
  ok(app.jobDrawerBody(v42, entry, 'overview').includes('<dt>Where</dt><dd>Review</dd>'), 'Where at another stage');
  ok(app.jobDrawerBody(v42, entry, 'overview').includes('data-t="file"'), 'the Backlog file tab');
  const file = app.jobDrawerBody(v42, entry, 'file');
  ok(file.includes('SF-DEMO-1'), 'the item ID from the status comment');
  ok(file.includes(app.esc(global.NOT_KNOWN_YET.itemFile)), 'the file itself is Not known yet');
});

test('the status bar has the mock-up\'s chips: main and connections, beside the source', () => {
  const base = { repository: 'contoso/target', actions: 0, problems: 0, readAt: null, sourceKind: 'snapshot', inWork: 'None', notKnownReads: 1 };
  const html = app.barHTML(base);
  ok(html.includes('main: CI result Not known yet'), 'main');
  ok(html.includes('Connections: 1 Not known'), 'connections with a read Not known');
  ok(app.barHTML(Object.assign({}, base, { notKnownReads: 0 })).includes('Connections: every read passed'), 'connections all read');
  ok(app.barHTML(Object.assign({}, base, { notKnownReads: null })).includes('Connections: Not known'), 'connections Not known');
  ok(html.includes('Released Not known yet'), 'the released version');
});

run('app review 1');
