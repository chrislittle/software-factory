/* SF-APP-MOCKUP-1: the app looks and works like the approved mock-up, with
 * real data only (design section 11).
 *
 * The page's own functions are lifted out of src/app/index.html and run with
 * the app-snapshot sample (schemas/samples/app-snapshot.json) and the
 * settings and registry samples the snapshot carries. What is proven here:
 * - the screens and the address: a fragment that is not a screen (the launch
 *   token of Start-SfApp) opens the Live view;
 * - the Live view: each job at its station; a job that waits for the owner in
 *   a "Waits for you" station of its own stage; building jobs by work type,
 *   with the registry's name; the Design stage says the step table has no
 *   state for it; the Not known column only when a job is Not known;
 * - the filter bar and arrange by where it runs; the return path counts come
 *   from the round labels, and a count no record holds is Not known (null);
 * - the tables: Backlog tabs, History, the open pull requests, sort and pages;
 * - the Set up screens from the registry and the settings file: a document
 *   the reader refused, or a file that is not there, says so;
 * - the job panel, the search and every part that opens: Close or Cancel and
 *   Escape (hard rule 10);
 * - no screen shows example data, and text from GitHub is escaped.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, test, eq, ok, run, REPO } = require('./_harness');

const PAGE = 'src/app/index.html';
const SAMPLE = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-snapshot.json'), 'utf8'));
const REGISTRY = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/work-types.json'), 'utf8'));
const SETTINGS = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/target-settings.json'), 'utf8'));

// Every table and every function of the page, lifted into one scope, so a
// screen calls the page's own helpers. The tables a test names below must be
// among them: a renamed table fails here, not in a later test.
const lifted = liftPage(PAGE);
const app = lifted.app;
const CONST_NAMES = lifted.consts;
const FUNCTION_NAMES = lifted.functions;
for (const c of ['PARTS', 'LIMITS', 'SCREENS', 'LIVE_STAGES', 'RUNS_ON_WORDS', 'NOT_KNOWN_YET', 'SECURITY_WORDS']) {
  if (!CONST_NAMES.includes(c)) { throw new Error('the page has no table ' + c); }
}

test('the lift read the page', () => {
  ok(FUNCTION_NAMES.length > 60, 'functions lifted: ' + FUNCTION_NAMES.length);
  ok(FUNCTION_NAMES.includes('liveStages') && FUNCTION_NAMES.includes('screenHTML'), 'the new functions are among them');
});

/* The sample's first repository, with the registry and settings samples in
 * it: the snapshot's own registry read failed, so a test that needs one puts
 * the registry sample in, as the reader would leave it. */
function repo(withRegistry) {
  const e = JSON.parse(JSON.stringify(SAMPLE.repositories[0]));
  if (withRegistry) {
    e.reads.registry = { result: 'ok', readAt: '2026-11-28T12:00:07Z', reason: null };
    e.registry = { result: 'ok', document: JSON.parse(JSON.stringify(REGISTRY)), reason: null };
  }
  return e;
}
const ALL = { workType: 'all', show: 'all', q: '' };
const issuesOf = list => list.map(v => v.issue);
function stationOf(stages, key) {
  for (const s of stages) { for (const st of s.stations) { if (st.key === key) { return st; } } }
  return null;
}

// ---- screens and the address ------------------------------------------------------

test('each screen of the mock-up has a key, and a fragment that is no screen opens the Live view', () => {
  const keys = global.SCREENS.filter(s => s.key).map(s => s.key);
  eq(keys, ['live', 'backlog', 'versions', 'releases', 'repository', 'history', 'trends',
    'work-types', 'routing', 'version-rules', 'compute', 'connections', 'settings'], 'the screens, in the order of the rail');
  eq(app.screenOf('#backlog'), 'backlog', 'a screen');
  eq(app.screenOf('#work-types'), 'work-types', 'a Set up screen');
  eq(app.screenOf('#launch=' + 'ab'.repeat(32)), 'live', 'the launch token of Start-SfApp is no screen');
  eq(app.screenOf(''), 'live', 'no fragment');
  eq(app.screenOf('#constructor'), 'live', 'a name of the object prototype is no screen');
  eq(app.screenOf(null), 'live', 'no location');
});

test('every screen paints, and none shows example data', () => {
  const entry = repo(true);
  const board = app.boardOf(entry);
  for (const s of global.SCREENS.filter(x => x.key)) {
    const html = app.screenHTML(s.key, modelOf(entry, board));
    ok(html.length > 100, s.key + ' paints');
    eq(/example data|Mock-up/i.test(html), false, s.key + ' has no example data tag');
  }
});

function modelOf(entry, board, extra) {
  const lists = { known: board.known, actions: board.known ? app.actionsOf(board) : [], problems: app.problemsOf(board, entry),
    activity: board.known ? app.activityOf(entry) : [] };
  return Object.assign({
    entry, board, lists, sourceKind: 'snapshot', list: null, now: Date.parse('2026-11-28T12:30:00Z'),
    filter: { workType: 'all', show: 'all', q: '' }, arrange: 'stage', tab: 'actions', wide: true,
    tables: { backlog: { tab: 'all', sort: 'issue', dir: -1, page: 0, per: 25, q: '' }, history: { sort: 'issue', dir: -1, page: 0, per: 25, q: '' } },
  }, extra || {});
}

// ---- the Live view -------------------------------------------------------------------

test('the Live view has the six stages of the mock-up, and Not known only when a job is Not known', () => {
  const entry = repo(true);
  const stages = app.liveStages(app.boardOf(entry), entry, ALL);
  eq(stages.map(s => s.key), ['intake', 'design', 'build', 'review', 'ci', 'merge', 'not-known'], 'stages');
  entry.jobs = entry.jobs.filter(j => j.issue !== 46);
  eq(app.liveStages(app.boardOf(entry), entry, ALL).map(s => s.key), ['intake', 'design', 'build', 'review', 'ci', 'merge'], 'no Not known stage');
});

test('each job is at the station of its state, and a job that waits for the owner is in Waits for you', () => {
  const entry = repo(true);
  const stages = app.liveStages(app.boardOf(entry), entry, ALL);
  eq(issuesOf(stationOf(stages, 'to-sort').jobs), [49], 'To sort');
  eq(issuesOf(stationOf(stages, 'ready').jobs), [45], 'Ready');
  eq(issuesOf(stationOf(stages, 'review').jobs), [42], 'Review');
  eq(stationOf(stages, 'ci').jobs.length, 0, 'the CI job waits for the owner, so it is not in the CI station');
  const you = stationOf(stages, 'you:ci');
  eq(issuesOf(you.jobs), [44], 'Waits for you in CI');
  eq(you.you, true, 'the station is marked as yours');
  eq(issuesOf(stationOf(stages, 'merged').jobs), [43], 'Merged');
  eq(issuesOf(stationOf(stages, 'stopped').jobs), [48], 'Stopped');
  eq(issuesOf(stationOf(stages, 'not-known').jobs), [46], 'Not known');
  eq(stationOf(stages, 'you:review'), null, 'no Waits for you station where nobody waits');
});

test('building jobs are in one station for each work type, with the name from the registry', () => {
  const entry = repo(true);
  entry.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  const stages = app.liveStages(app.boardOf(entry), entry, ALL);
  const st = stationOf(stages, 'building:claude-code-pc-builder');
  ok(st, 'a station for the work type');
  eq(st.name, 'Claude Code builder on the PC', 'the registry name');
  eq(issuesOf(st.jobs), [47], 'its job');
  // The registry read failed in the sample itself: the key is shown, never a guessed name.
  const bare = repo(false);
  bare.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  eq(stationOf(app.liveStages(app.boardOf(bare), bare, ALL), 'building:claude-code-pc-builder').name, 'claude-code-pc-builder', 'the key when the registry is Not known');
  // A building job with no work type label and no status: its own station.
  const none = repo(true);
  none.jobs.find(j => j.issue === 47).labels = ['factory:building', 'round:1'];
  eq(stationOf(app.liveStages(app.boardOf(none), none, ALL), 'building:').name, 'Work type: Not known', 'no work type');
});

test('the Design stage says that the step table has no state for it', () => {
  const entry = repo(true);
  const design = app.liveStages(app.boardOf(entry), entry, ALL).find(s => s.key === 'design');
  eq(design.stations.length, 0, 'no station');
  eq(design.notKnownYet, 'The step table has no design state yet. No job can show here.', 'why');
});

test('the closed stations show the newest jobs, and say how many more', () => {
  const entry = repo(true);
  const base = entry.jobs.find(j => j.issue === 43);
  for (let i = 0; i < 12; i++) { const j = JSON.parse(JSON.stringify(base)); j.issue = 100 + i; j.status = { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null }; entry.jobs.push(j); }
  const st = stationOf(app.liveStages(app.boardOf(entry), entry, ALL), 'merged');
  eq(st.jobs.length, global.LIMITS.shownClosedJobs, 'the newest 10');
  eq(st.more, 3, 'and 3 more');
  eq(st.jobs[0].issue, 111, 'newest first');
});

test('a failed issues read gives no stage at all, and the Live view says Not known, never "No job"', () => {
  const b = app.boardOf(SAMPLE.repositories[1]);
  eq(app.liveStages(b, SAMPLE.repositories[1], ALL), [], 'no stages');
  const html = app.liveHTML(b, { entry: SAMPLE.repositories[1], filter: ALL, arrange: 'stage' });
  ok(html.includes('Not known'), 'Not known');
  eq(html.includes('No job'), false, 'never no job');
});

test('the filter bar: by work type, waits for you, problems, sent back, risky path and a search', () => {
  const entry = repo(true);
  const views = app.boardOf(entry).jobs;
  const pick = f => views.filter(v => app.matchJob(v, Object.assign({}, ALL, f))).map(v => v.issue).sort();
  eq(pick({}), [42, 43, 44, 45, 46, 47, 48, 49], 'all');
  eq(pick({ show: 'you' }), [44], 'waits for you');
  eq(pick({ show: 'problems' }), [46, 47], 'a Not known state and a status the reader refused');
  eq(pick({ show: 'back' }), [42, 44], 'open jobs in round 2 or 3');
  eq(pick({ show: 'risk' }), [42], 'a risk label');
  eq(pick({ workType: 'copilot-agent' }), [44], 'one work type');
  eq(pick({ q: 'summary' }), [42], 'a word of the title');
  eq(pick({ q: 'sf-demo-3' }), [44], 'the item, in any case');
  eq(pick({ q: '#45' }), [45], 'the issue number');
  eq(pick({ q: '#52' }), [44], 'the pull request number');
});

test('sent back counts only jobs that are still open, and a merged job past round 1 is not one', () => {
  // Mutation survivor (SF-APP-MOCKUP-1): the sample had no closed job past round 1.
  const entry = repo(true);
  entry.jobs.find(j => j.issue === 43).labels = ['factory:merged', 'worker:pc-claude', 'round:2'];
  const views = app.boardOf(entry).jobs;
  eq(views.filter(v => app.matchJob(v, Object.assign({}, ALL, { show: 'back' }))).map(v => v.issue).sort(), [42, 44], 'the merged job in round 2 is not sent back');
  eq(app.returnCounts(app.boardOf(entry)).sentBack, 2, 'and the count leaves it out');
});

test('the Backlog has a Not known tab only when a job is Not known', () => {
  const entry = repo(true);
  entry.jobs = entry.jobs.filter(j => j.issue !== 46);
  eq(app.backlogTabsOf(app.boardOf(entry)).map(t => t.key), ['to-sort', 'ready', 'in-job', 'closed', 'all'], 'no Not known tab');
  eq(app.backlogTabsOf(app.boardOf(SAMPLE.repositories[1])).map(t => t.count), [null, null, null, null, null], 'a failed read: every count Not known, and no Not known tab');
});

test('a filter hides jobs from a station and says how many', () => {
  const entry = repo(true);
  const stages = app.liveStages(app.boardOf(entry), entry, Object.assign({}, ALL, { show: 'you' }));
  eq(stationOf(stages, 'review').jobs.length, 0, 'the review job is hidden');
  eq(stationOf(stages, 'review').hidden, 1, 'one hidden');
  eq(issuesOf(stationOf(stages, 'you:ci').jobs), [44], 'the job that waits is shown');
});

test('arrange by where it runs: one column for each place of the registry, and Not known apart', () => {
  const entry = repo(true);
  entry.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  const cols = app.placesOf(app.boardOf(entry), entry, ALL);
  const keys = cols.map(c => c.key);
  ok(keys.includes('you'), 'a column for what waits for you');
  ok(keys.includes('pc'), 'the owner\'s PC');
  const pc = cols.find(c => c.key === 'pc');
  const st = pc.stations.find(s => s.key === 'type:claude-code-pc-builder');
  eq(issuesOf(st.jobs), [47], 'the PC builder holds its job');
  eq(issuesOf(cols.find(c => c.key === 'you').stations[0].jobs), [44], 'the job that waits');
  const unknown = cols.find(c => c.key === 'not-known');
  ok(unknown, 'jobs whose work type is not in the registry');
  ok(issuesOf(unknown.stations[0].jobs).includes(42), 'pc-claude is not in the registry sample');
  // Only open jobs: a merged or stopped job runs nowhere.
  const all = [].concat(...cols.map(c => [].concat(...c.stations.map(s => issuesOf(s.jobs)))));
  eq(all.includes(43) || all.includes(48), false, 'no closed job');
  // With the registry Not known, every open job is in the Not known column.
  const bare = repo(false);
  const bareCols = app.placesOf(app.boardOf(bare), bare, ALL);
  eq(bareCols.map(c => c.key), ['you', 'queue', 'not-known'], 'only what waits for you, what has not started, and Not known');
  eq(issuesOf(cols.find(c => c.key === 'queue').stations[0].jobs).sort(), [45, 49], 'To sort and Ready have not started');
  // A place shows only when a work type there is on, or a job is there.
  eq(keys.includes('azure-functions'), false, 'the Azure Functions coordinator is off and holds no job');
});

test('the return paths: sent back counts the open jobs in round 2 or 3; found by a worker is Not known', () => {
  const entry = repo(true);
  eq(app.returnCounts(app.boardOf(entry)), { sentBack: 2, found: null }, 'two open jobs past round 1, and no record of found items');
  eq(app.returnCounts(app.boardOf(SAMPLE.repositories[1])), { sentBack: null, found: null }, 'a failed read is Not known');
  const words = app.returnsText({ sentBack: null, found: null });
  ok(words.back.includes('Not known'), 'Not known on screen');
  ok(app.returnsText({ sentBack: 2, found: null }).back.includes('2'), 'the count on screen');
});

// ---- tables ------------------------------------------------------------------------------

test('Backlog tabs count the job tickets by state, and say the item files are Not known yet', () => {
  const tabs = app.backlogTabsOf(app.boardOf(repo(true)));
  eq(tabs.map(t => [t.key, t.count]), [['to-sort', 1], ['ready', 1], ['in-job', 3], ['closed', 2], ['not-known', 1], ['all', 8]], 'tabs');
  eq(app.backlogRows(app.boardOf(repo(true)), 'in-job').map(v => v.issue).sort(), [42, 44, 47], 'building, review and CI');
  const html = app.sBacklog(modelOf(repo(true), app.boardOf(repo(true))));
  ok(html.includes(global.NOT_KNOWN_YET.backlog), 'the item files with no job ticket are Not known yet');
});

test('sort and pages: the order, the direction and a page past the end', () => {
  const rows = [{ issue: 3, t: 'b' }, { issue: 1, t: 'c' }, { issue: 2, t: 'a' }];
  eq(app.sortRows(rows, 'issue', 1).map(r => r.issue), [1, 2, 3], 'up');
  eq(app.sortRows(rows, 'issue', -1).map(r => r.issue), [3, 2, 1], 'down');
  eq(app.sortRows(rows, 't', 1).map(r => r.t), ['a', 'b', 'c'], 'text');
  eq(rows.map(r => r.issue), [3, 1, 2], 'the list itself is not changed');
  const many = Array.from({ length: 60 }, (_, i) => ({ issue: i }));
  const p = app.pageRows(many, 1, 25);
  eq([p.page, p.pages, p.from, p.to, p.total, p.rows.length], [1, 3, 26, 50, 60, 25], 'page 2 of 3');
  const last = app.pageRows(many, 9, 25);
  eq([last.page, last.from, last.to, last.rows.length], [2, 51, 60, 10], 'a page past the end is the last page');
  const none = app.pageRows([], 0, 25);
  eq([none.page, none.pages, none.from, none.to], [0, 1, 0, 0], 'no row');
});

test('History lists the merged and stopped jobs, with the merge time from the pull request', () => {
  const rows = app.historyRows(app.boardOf(repo(true)));
  eq(rows.map(r => [r.issue, r.result, r.mergedAt]), [[48, 'Stopped', null], [43, 'Merged', '2026-11-28T10:14:00Z']].sort((a, b) => b[0] - a[0]), 'rows');
});

test('a merged job with no merged pull request in the read shows its merge time as Not known, a stopped one as None', () => {
  // Measured in factory-sandbox (SF-APP-MOCKUP-1): a merged job ticket whose
  // pull request does not say Closes #<issue>. "None" would say it never merged.
  const entry = repo(true);
  entry.pullRequests = entry.pullRequests.filter(p => p.number !== 51);
  const board = app.boardOf(entry);
  eq(app.historyRows(board).find(r => r.issue === 43).mergedAt, null, 'no merge time in the read');
  const html = app.sHistory(modelOf(entry, board));
  // The last cell of the row is "Merged at".
  const mergedAt = issue => html.split('<tr data-row="' + issue + '">')[1].split('</tr>')[0].split('<td').pop();
  ok(mergedAt(43).includes('Not known'), 'merged: Not known');
  eq(mergedAt(43).includes('>None<'), false, 'merged: never None');
  ok(mergedAt(48).includes('>None<'), 'stopped: None');
});

test('the job panel says the stage under its title, as the mock-up does', () => {
  const board = app.boardOf(repo(true));
  const v = board.jobs.find(x => x.issue === 44);
  const html = app.drawerHTML('job', v.title, 'Job ticket #44', '<p>x</p>', app.stagePill(v));
  ok(html.split('</header>')[0].includes('CI, waits for you'), 'the stage pill is in the header');
});

test('the side panel stands beside the stages only on a window as wide as the mock-up says', () => {
  eq(global.LIMITS.wideDockPx, 1760, 'the mock-up puts the side panel beside the stages from 1760 pixels');
  eq(global.ui.tab, 'flow', 'a narrow window opens on the stages, as the mock-up does');
  const entry = repo(true);
  const board = app.boardOf(entry);
  const wide = app.sLive(modelOf(entry, board, { tab: 'flow', wide: true }));
  ok(wide.includes('id="canvas"') && wide.includes('aria-selected="true" aria-controls="tabpanel">Your actions'), 'wide: the stages and Your actions beside them');
  const narrow = app.sLive(modelOf(entry, board, { tab: 'flow', wide: false }));
  ok(narrow.includes('id="canvas"') && !narrow.includes('id="dock"'), 'narrow, Flow: the stages only');
  const narrowActs = app.sLive(modelOf(entry, board, { tab: 'actions', wide: false }));
  ok(!narrowActs.includes('id="canvas"') && narrowActs.includes('id="dock"'), 'narrow, Your actions: the side panel only');
});

test('the open pull requests come from the snapshot, with their CI result runs in words', () => {
  const rows = app.pullRows(repo(true));
  eq(rows.map(r => [r.number, r.closes, r.runs]), [[50, [42], 'In progress'], [52, [44], 'Cancelled']], 'open pull requests only');
  const failed = repo(true);
  failed.pullRequests = null;
  eq(app.pullRows(failed), null, 'a failed read is Not known, never an empty list');
});

/* SF-APP-CI-READ-WORDS-1: the snapshot writer makes ciResultRuns null when a
 * read of the CI result runs failed, also for a jobs page with no jobs field
 * (tests/unit/PagedList.Tests.ps1, AppSnapshot.Tests.ps1). The app must show
 * that as Not known, and only an empty list as None yet. */
test('a pull request whose CI result runs read failed shows Not known, and one with no CI result job yet shows None yet', () => {
  const entry = repo(true);
  const open = entry.pullRequests.filter(p => p.state === 'open');
  ok(open.length >= 2, 'the sample has two open pull requests');
  open[0].ciResultRuns = null;
  open[1].ciResultRuns = [];
  const rows = app.pullRows(entry);
  eq(rows.map(r => [r.number, r.runs]), [[open[0].number, 'Not known'], [open[1].number, 'None yet']], 'null is Not known; an empty list is None yet');
});

// ---- Set up screens from the registry and the settings file ---------------------------

test('Work types come from the registry, grouped by role, with the open jobs of each', () => {
  const entry = repo(true);
  entry.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  const w = app.workTypeRows(entry, app.boardOf(entry));
  eq(w.known, true, 'known');
  const builders = w.groups.find(g => g.key === 'builder');
  const pc = builders.rows.find(r => r.key === 'claude-code-pc-builder');
  eq(pc.name, 'Claude Code builder on the PC', 'name');
  eq(pc.runsOn, 'Your PC', 'where it runs, in words');
  eq(pc.running, 1, 'one open job');
  eq(pc.limit, 'At most 4 at once, shared by the group pc', 'the limit in words');
  eq(pc.state, 'On', 'state');
  const unproven = builders.rows.find(r => r.key === 'copilot-cli-pc-builder');
  eq(unproven.proof, 'To prove', 'a work type no probe measured');
  const bare = app.workTypeRows(repo(false), app.boardOf(repo(false)));
  eq(bare.known, false, 'the sample registry read failed');
  eq(bare.why, 'GitHub answered HTTP 502 for the work-type registry.', 'why');
  const none = repo(false);
  none.registry = { result: 'none', document: null, reason: null };
  none.reads.registry = { result: 'ok', readAt: '2026-11-28T12:00:07Z', reason: null };
  eq(app.workTypeRows(none, app.boardOf(none)).why, 'The work-type registry is not in the repository.', 'no file');
});

test('the routing rules are the builders in their order, and say which ones routing skips', () => {
  const r = app.routingRows(repo(true));
  eq(r.known, true, 'known');
  const orders = r.rows.map(x => x.order);
  eq(orders, orders.slice().sort((a, b) => a - b), 'lowest order first');
  ok(r.rows.every(x => REGISTRY.workTypes.find(t => t.key === x.key).roles.includes('builder')), 'builders only');
  const cli = r.rows.find(x => x.key === 'copilot-cli-pc-builder');
  eq(cli.skipped, 'Routing skips it: no probe measured it, and the owner did not accept that.', 'a to-prove builder');
  const pc = r.rows.find(x => x.key === 'claude-code-pc-builder');
  eq(pc.skipped, null, 'a proven builder that is on');
  ok(pc.canDo.includes('A risky job'), 'what it can take, in words');
});

test('Settings and Version rules come from the settings file; a value not set says so', () => {
  const entry = repo(true);
  entry.settings.document = JSON.parse(JSON.stringify(SETTINGS));
  const s = app.settingsRows(entry);
  eq(s.known, true, 'known');
  const by = Object.fromEntries(s.rows);
  eq(by['The factory merges by itself'], SETTINGS.factoryMergesByItself ? 'Yes' : 'No', 'merges by itself');
  eq(by['Control issue'], SETTINGS.controlIssue === null ? 'Not set. The guard refuses every merge as Not known.' : '#' + SETTINGS.controlIssue, 'control issue');
  const v = app.versionLimitRows(entry);
  eq(v.known, true, 'version limits known');
  eq(v.rows[0][0], 'Must items', 'the first limit');
  // Mutation survivor (SF-APP-MOCKUP-1): both values of the control issue, each with its words.
  entry.settings.document.controlIssue = null;
  eq(Object.fromEntries(app.settingsRows(entry).rows)['Control issue'], 'Not set. The guard refuses every merge as Not known.', 'no control issue');
  entry.settings.document.controlIssue = 27;
  eq(Object.fromEntries(app.settingsRows(entry).rows)['Control issue'], '#27', 'a control issue');
  // SF-COORDINATOR-GUARD-1 review: the coordinator refuses the merge call
  // when the settings name it (design section 5), so the app says so.
  entry.settings.document.mergeCall = 'coordinator-routine';
  eq(Object.fromEntries(app.settingsRows(entry).rows)['Who makes the merge call'],
    'The coordinator. The coordinator refuses this merge call, so a job the guard allows waits for you.', 'the coordinator refuses the merge call');
  entry.settings.document.mergeCall = 'owner-command';
  eq(Object.fromEntries(app.settingsRows(entry).rows)['Who makes the merge call'], 'Your merge command', 'the merge command');
  // SF-MERGE-WORKFLOW-1: settings version 9 added merge-workflow.
  entry.settings.document.mergeCall = 'merge-workflow';
  eq(Object.fromEntries(app.settingsRows(entry).rows)['Who makes the merge call'], 'The merge workflow, with the merge GitHub App', 'the merge workflow');
  const sampleRepo = repo(true);
  const vs = app.versionLimitRows(sampleRepo);
  // SF-APP-HONEST-1: no code uses a limit yet, so no default applies.
  eq(vs.rows[0][1], 'Not set', 'the snapshot sample sets no limit');
  eq(app.versionFacts(sampleRepo).inWork, 'None', 'no version in work');
  sampleRepo.settings.document.versionInWork = '1.2.0';
  eq(app.versionFacts(sampleRepo).inWork, '1.2.0', 'the version in work');
  const second = JSON.parse(JSON.stringify(SAMPLE.repositories[1]));
  eq(app.settingsRows(second).why, 'The settings file is not in the repository.', 'no file');
  eq(app.versionFacts(second).inWork, 'Not known', 'no settings file, so the version is Not known');
  const failed = repo(true);
  failed.reads.settings = { result: 'failed', readAt: '2026-11-28T12:00:06Z', reason: 'GitHub answered HTTP 500.' };
  eq(app.settingsRows(failed).known, false, 'a failed read is Not known');
  eq(app.settingsRows(failed).why, 'GitHub answered HTTP 500.', 'with the reason of the read');
});

test('Compute groups the work types by where they run, and the CI runners come from the settings file', () => {
  const entry = repo(true);
  const c = app.computeRows(entry, app.boardOf(entry));
  eq(c.known, true, 'known');
  ok(c.places.some(p => p.label === 'Your PC'), 'the PC');
  eq(c.ciRunners, ['ubuntu-latest'], 'the CI runners of the settings file');
});

// ---- the job panel, the search and the parts that open ------------------------------------

test('the gates of a job come from its status comment, and Not known without one', () => {
  const entry = repo(true);
  const board = app.boardOf(entry);
  const g42 = Object.fromEntries(app.gatesOf(board.jobs.find(v => v.issue === 42)));
  eq(g42, { 'Independent review': 'SHIP', 'Security pass': 'None yet', 'CI result': 'None yet', 'Merge': 'Not yet' }, 'job 42');
  const g43 = Object.fromEntries(app.gatesOf(board.jobs.find(v => v.issue === 43)));
  eq(g43['Security pass'], 'Not needed', 'no risky path');
  eq(g43['Merge'], 'Merged', 'merged');
  const g45 = Object.fromEntries(app.gatesOf(board.jobs.find(v => v.issue === 45)));
  eq(Object.values(g45), ['Not known', 'Not known', 'Not known', 'Not known'], 'no status comment');
});

test('the search finds a job by title, item, issue or pull request, 8 at most', () => {
  const entry = repo(true);
  const board = app.boardOf(entry);
  eq(app.searchJobs(board, 'input').map(v => v.issue).sort(), [43, 46], 'by title');
  eq(app.searchJobs(board, '#52').map(v => v.issue), [44], 'by pull request');
  eq(app.searchJobs(board, '').length, 0, 'nothing for nothing');
  const many = repo(true);
  for (let i = 0; i < 20; i++) { const j = JSON.parse(JSON.stringify(many.jobs[0])); j.issue = 200 + i; j.status.document.issue = 200 + i; many.jobs.push(j); }
  eq(app.searchJobs(app.boardOf(many), 'summary').length, 8, 'eight at most');
  eq(app.searchJobs(app.boardOf(SAMPLE.repositories[1]), 'x').length, 0, 'no read, no result');
});

test('the job panel shows the labels, the status comment and the GitHub links, all escaped', () => {
  const entry = repo(true);
  entry.jobs.find(j => j.issue === 42).title = '<img src=x onerror=alert(1)>';
  const v = app.boardOf(entry).jobs.find(x => x.issue === 42);
  const body = app.jobDrawerBody(v, entry, 'overview');
  ok(body.includes('https://github.com/contoso/target/issues/42'), 'the issue link');
  ok(body.includes('https://github.com/contoso/target/pull/50'), 'the pull request link');
  const rec = app.jobDrawerBody(v, entry, 'issue');
  for (const l of ['factory:review', 'worker:pc-claude', 'round:2']) { ok(rec.includes(l), 'label ' + l); }
  ok(rec.includes('The security reviewer runs on the head commit.'), 'the status comment reason');
  const html = app.drawerHTML('job', v.title, 'Job #42', body);
  eq(html.includes('<img'), false, 'no tag from a title');
  ok(/<button[^>]*data-close="job"[^>]*>Close<\/button>/.test(html), 'the panel has Close');
});

test('every part that opens has its button, and Escape closes the one on top', () => {
  // Review round 1: the message after the pause answer is a part too (Close and Escape).
  eq(Object.keys(global.PARTS).sort(), ['job', 'pause', 'picker', 'search', 'toast', 'type'], 'the parts');
  eq(global.PARTS.job.button, 'Close', 'the job panel only shows information');
  eq(global.PARTS.type.button, 'Close', 'the work type panel only shows information');
  eq(global.PARTS.search.button, 'Close', 'the search results only show information');
  eq(global.PARTS.picker.button, 'Cancel', 'the picker holds a choice');
  ok(/<button[^>]*data-close="type"[^>]*>Close<\/button>/.test(app.drawerHTML('type', 'x', 'Work type', '<p>x</p>')), 'the type panel button');
  const board = app.boardOf(repo(true));
  ok(/<button[^>]*data-close="search"[^>]*>Close<\/button>/.test(app.searchHTML(app.searchJobs(board, 'input'), 'input')), 'the search button');
  ok(/<button[^>]*data-close="search"[^>]*>Close<\/button>/.test(app.searchHTML([], 'zzz')), 'the search button with no result');
  eq(app.keyAction(['job', 'pause'], 'Escape'), 'pause', 'the top part');
});

test('the status bar offers Pause only when Start-SfApp serves the page, and says the pause is Not known', () => {
  const base = { repository: 'contoso/target', actions: 1, problems: 3, readAt: '2026-11-28T12:00:00Z', inWork: 'None' };
  const served = app.barHTML(Object.assign({ sourceKind: 'server' }, base));
  ok(/data-open="pause"/.test(served), 'the Pause button');
  ok(served.includes('Pause: Not known'), 'the pause state is Not known before an action');
  eq(/data-open="pause"/.test(app.barHTML(Object.assign({ sourceKind: 'snapshot' }, base))), false, 'no Pause for a snapshot file');
  ok(served.includes('Your actions: 1'), 'the count of Your actions');
});

test('the rail counts open jobs and failed reads, and says Not known when the jobs could not be read', () => {
  const entry = repo(false);
  const board = app.boardOf(entry);
  const c = app.navCounts(board, entry);
  eq(c.live, 6, 'open jobs: not merged or stopped');
  eq(c.connections, 1, 'one failed read in the sample: the registry');
  eq(app.navCounts(app.boardOf(repo(true)), repo(true)).connections, 0, 'every read passed');
  eq(app.navCounts(app.boardOf(SAMPLE.repositories[1]), SAMPLE.repositories[1]).live, null, 'Not known');
  const html = app.navHTML('live', { live: null, connections: 2 });
  ok(/aria-current="page"[^>]*>[\s\S]*Live view/.test(html), 'the current screen');
  eq(html.includes('>0<'), false, 'no 0 for a count that is Not known');
  ok(/class="n unk"[^>]*><span class="sr">Not known<\/span>/.test(html), 'the count says Not known, with the hatch');
  eq(/>null<|>undefined</.test(html), false, 'no empty value as a count');
  ok(app.navHTML('live', { live: 6, connections: 0 }).includes('<span class="n" title="Open jobs">6</span>'), 'a count that was read');
});

test('a screen the snapshot cannot fill says Not known yet, with what it needs', () => {
  const entry = repo(true);
  const m = modelOf(entry, app.boardOf(entry));
  for (const [screen, key] of [['trends', 'trends'], ['releases', 'releases'], ['versions', 'versions'], ['repository', 'main']]) {
    ok(app.screenHTML(screen, m).includes(app.esc(global.NOT_KNOWN_YET[key])), screen + ' says Not known yet');
  }
  ok(app.nkYet('A', 'B').includes('class="nkbox"'), 'with the hatch');
});

test('the Release button is there, disabled, with the reason', () => {
  const entry = repo(true);
  const html = app.sReleases(modelOf(entry, app.boardOf(entry)));
  ok(/<button[^>]*disabled[^>]*>Release<\/button>/.test(html), 'disabled');
  ok(html.includes(app.esc(global.NOT_KNOWN_YET.releaseButton)), 'the reason');
});

run('app console');
