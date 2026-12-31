/* The five pages of the app and their lists, with real data only (design
 * section 11; SF-APP-MOCKUP-1, SF-APP-DESIGN-A-1).
 *
 * The page's own functions are lifted out of src/app/index.html and run with
 * the app-snapshot sample (schemas/samples/app-snapshot.json) and the
 * settings and registry samples the snapshot carries. What is proven here:
 * - the pages and the address: a fragment that is no page (the launch token
 *   of Start-SfApp) opens Jobs, and an old address opens its new place;
 * - Jobs: each job is in one group, and a job that waits for the owner is in
 *   Your actions; the group Not known only when a job is Not known; a failed
 *   read never says "Nothing waits for you";
 * - Backlog, History and Releases: their groups, their order, Show more;
 * - Settings, from the registry and the settings file: a document the reader
 *   refused, or a file that is not there, says so;
 * - the job view, the search and every part that opens: a way back and Escape
 *   (hard rule 10);
 * - no page shows example data, and text from GitHub is escaped.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, modelOf: fullModel, test, eq, ok, run, REPO } = require('./_harness');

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
for (const c of ['PARTS', 'LIMITS', 'PLACES', 'SETTING_PARTS', 'SETTING_PLACES', 'RUNS_ON_WORDS', 'NOT_KNOWN_YET', 'SECURITY_WORDS']) {
  if (!CONST_NAMES.includes(c)) { throw new Error('the page has no table ' + c); }
}

test('the lift read the page', () => {
  ok(FUNCTION_NAMES.length > 60, 'functions lifted: ' + FUNCTION_NAMES.length);
  ok(FUNCTION_NAMES.includes('groupsOf') && FUNCTION_NAMES.includes('detailHTML'), 'the new functions are among them');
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
const modelOf = (entry, extra) => fullModel(app, entry, extra);
const idsOf = g => (g ? g.rows.map(r => r.id) : null);
const groupOf = (groups, key) => groups.find(g => g.key === key);
const jobsOf = (entry, extra) => app.jobsGroups(modelOf(entry, extra));

// ---- the pages and the address ------------------------------------------------------

test('each page has a key, and a fragment that is no page opens Jobs', () => {
  eq(global.PLACES.map(p => p.key), ['jobs', 'backlog', 'releases', 'history', 'settings'], 'the pages, in the order of the top bar');
  const at = hash => { const x = app.placeOf(hash); return [x.place, x.sel]; };
  eq(at('#backlog'), ['backlog', null], 'a page');
  eq(at('#jobs/42'), ['jobs', '42'], 'a job');
  eq(at('#settings/rules'), ['settings', 'rules'], 'a part of Settings');
  eq(at('#launch=' + 'ab'.repeat(32)), ['jobs', null], 'the launch token of Start-SfApp is no page');
  eq(at(''), ['jobs', null], 'no fragment');
  eq(at('#constructor'), ['jobs', null], 'a name of the object prototype is no page');
  eq(at('#jobs/<img>'), ['jobs', null], 'no other text is a selection');
  eq(at(null), ['jobs', null], 'no location');
  global.ui.sel.settings = 'other';
  eq(app.selectionOf('settings', modelOf(repo(true))), 'work-types', 'a part of Settings that is not there is the first one');
  global.ui.sel.settings = null;
});

test('every page and every part of Settings paints, and none shows example data', () => {
  const entry = repo(true);
  for (const details of [false, true]) {
    const m = modelOf(entry, { details });
    const all = global.PLACES.filter(p => p.key !== 'settings').map(p => [p.key, null]).concat(global.SETTING_PARTS.map(p => ['settings', p.key]), [['jobs', '42'], ['history', 'activity']]);
    for (const [place, sel] of all) {
      const list = app.groupsOf(place, m), first = sel || (list.find(g => g.rows.length) || { rows: [{ id: null }] }).rows[0].id;
      const html = app.listHTML(list, first, 50) + app.detailHTML(place, first, m);
      ok(html.length > 300, place + ' ' + first + ' paints');
      eq(/example data|Mock-up|undefined|\bNaN\b|\[object/i.test(html), false, place + ' ' + first + ' has no example data and no empty value');
    }
  }
});

// ---- Jobs ---------------------------------------------------------------------------

test('each job is in one group, and a job that waits for the owner is in Your actions', () => {
  const groups = jobsOf(repo(true));
  eq(groups.map(g => g.title), ['Your actions', 'Problems', 'In work', 'Ready', 'Not known', 'To sort', 'Merged on Saturday, November 28'].map(t => (t.startsWith('Merged') ? 'Merged today' : t)), 'the groups, in order');
  eq(idsOf(groupOf(groups, 'need')), ['44'], 'the CI job waits for the owner');
  eq(idsOf(groupOf(groups, 'work')), ['42', '47'], 'in work: the job nearest to its merge first, and no job that waits');
  eq(idsOf(groupOf(groups, 'ready')), ['45'], 'Ready');
  eq(idsOf(groupOf(groups, 'unknown')), ['46'], 'Not known');
  eq(groupOf(groups, 'sort').go, ['backlog', '1 job ticket waits for the decider. Open the backlog'], 'To sort is one line to the Backlog');
  eq(idsOf(groupOf(groups, 'done')), ['43'], 'the newest day with merged jobs');
});

// Fix round of SF-APP-DESIGN-A-1: the first rule showed the merged jobs of the
// day of the read only. Jobs was then almost empty when nothing ran that day.
test('the merged jobs of Jobs are the ones of the newest day with merged jobs, and the group names that day', () => {
  const entry = repo(true);
  const more = (issue, at) => {
    const j = JSON.parse(JSON.stringify(entry.jobs.find(x => x.issue === 43)));
    Object.assign(j, { issue, pullRequest: { result: 'one', number: issue + 500 }, status: { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null } });
    entry.jobs.push(j);
    entry.pullRequests.push(Object.assign({}, entry.pullRequests.find(p => p.number === 51), { number: issue + 500, closesIssues: [issue], mergedAt: at }));
  };
  entry.pullRequests.find(p => p.number === 51).mergedAt = '2026-11-25T18:00:00Z';
  // The lower job number merged later: the order comes from the merge time.
  more(60, '2026-11-26T17:00:00Z');
  more(61, '2026-11-26T15:00:00Z');
  const done = groupOf(jobsOf(entry), 'done');
  eq([done.title, idsOf(done)], ['Merged on Thursday, November 26', ['60', '61']], 'two days before the read, newest first, and no job of an earlier day');
  entry.jobs = entry.jobs.filter(j => !j.open || app.boardOf(entry).jobs.find(v => v.issue === j.issue).stage === 'merged');
  global.ui.sel.jobs = null;
  eq(app.selectionOf('jobs', modelOf(entry)), '60', 'nothing runs: the newest merged job is open');
  global.ui.sel.jobs = null;
  const old = jobsOf(repo(true), { now: Date.parse('2026-12-03T12:00:00Z') });
  eq(groupOf(old, 'done').title, 'Merged on Saturday, November 28', 'never "today" for an old read');
  const failed = repo(true);
  failed.pullRequests = null;
  ok(groupOf(jobsOf(failed), 'done').note.startsWith('Not known.'), 'pull requests that were not read: Not known, never no merge');
});

// Re-check of the first fix round: a merged job that opened by itself stayed
// open when a later read had a job for the owner.
test('an ended job that the page opened gives way to a job of Your actions or one in work, and a job that the owner selected stays', () => {
  const only = issues => { const e = repo(true); e.jobs = e.jobs.filter(j => issues.includes(j.issue)); return modelOf(e); };
  const fresh = () => { global.ui.sel.jobs = null; global.ui.chosenByPage.jobs = null; return app.selectionOf('jobs', only([43])); };
  global.document = { querySelectorAll: undefined, getElementById: () => null };
  for (const [issue, why] of [[44, 'Your actions'], [42, 'in work']]) {
    eq(fresh(), '43', 'the merged job opens by itself');
    eq(app.selectionOf('jobs', only([43])), '43', 'a read with nothing new keeps it');
    eq(app.selectionOf('jobs', only([43, 45])), '43', 'a job that is Ready asks for nothing');
    eq(app.selectionOf('jobs', only([43, issue])), String(issue), why);
    eq(app.selectionOf('jobs', only([43, issue, 44, 42])), String(issue), 'a job in work that opened by itself stays: only an ended one gives way');
  }
  for (const [name, choose] of [['a row', () => app.ownerChose('jobs')], ['a line of What happened', () => app.onAction({ getAttribute: k => ({ 'data-a': 'event', 'data-v': 'x' })[k] })]]) {
    eq(fresh(), '43', name);
    global.ui.place = 'jobs';
    try { choose(); } catch (e) { /* this test has no page to paint */ }
    eq(app.selectionOf('jobs', only([43, 44])), '43', 'the owner used it: ' + name);
  }
  const written = [];
  global.window = { location: { hash: '' }, history: { replaceState: (a, b, to) => written.push(to) } };
  fresh();
  app.setAddress();
  app.ownerChose('jobs');
  app.setAddress();
  eq(written, ['#jobs', '#jobs/43'], 'the address holds only what the owner selected, so a reload chooses again');
  delete global.window;
  Object.assign(global.ui, { open: [], openers: [], event: null });
  global.ui.sel.jobs = null;
  delete global.document;
});

test('no job that waits: "Nothing waits for you", only when the job tickets were read', () => {
  const entry = repo(true);
  entry.jobs = entry.jobs.filter(j => j.issue !== 44);
  eq(jobsOf(entry)[0].title, 'Nothing waits for you', 'the answer of a read that worked');
  const failed = jobsOf(SAMPLE.repositories[1]);
  eq(failed.some(g => g.title === 'Nothing waits for you'), false, 'a failed read never says it');
  ok(failed[0].note.startsWith('Not known. '), 'it says Not known, with why');
  ok(app.listHTML(failed, null, 50).includes(app.esc(app.boardOf(SAMPLE.repositories[1]).why)), 'and the reason is on the page');
  const html = app.detailHTML('jobs', null, modelOf(SAMPLE.repositories[1]));
  ok(html.includes('Not known') && !html.includes('No job'), 'the right side says Not known, never "No job"');
});

test('no job at all: the page says how a job starts, and only a page with no open job says it', () => {
  const how = global.VALUE_WORDS.add;
  const entry = repo(true);
  entry.jobs = [];
  entry.pullRequests = [];
  for (const place of ['jobs', 'backlog']) {
    const html = app.detailHTML(place, null, modelOf(entry));
    ok(html.includes(how), place + ': ' + html);
    // The list of the backlog says it already: the page says one thing one time.
    const all = app.listHTML(app.groupsOf(place, modelOf(entry)), null, 50) + html;
    eq([all.split('No job is here now.').length, all.split('No job waits here.').length], place === 'jobs' ? [2, 1] : [1, 2], place + ': that no job is here');
    eq(all.split(how).length, 2, place + ': how to add work, one time');
    eq(/docs\/backlog|OPEN|on main/.test(all), false, place + ': no words of the code');
  }
  ok(app.listHTML(app.groupsOf('backlog', modelOf(repo(true))), null, 50).includes(how), 'a backlog with jobs says how to add work');
  const sorting = repo(true);
  sorting.jobs = sorting.jobs.filter(j => j.issue === 49);
  ok(!app.detailHTML('jobs', null, modelOf(sorting)).includes(how), 'a job ticket waits at To sort: a job did start');
});

test('a selection that a page cannot show is the first row: a number in Settings or Releases never stops the page', () => {
  const m = modelOf(repo(true)), keep = Object.assign({}, global.ui.sel);
  for (const [place, first] of [['settings', 'work-types'], ['releases', 'version-in-work']]) {
    global.ui.sel[place] = '12';
    eq(app.selectionOf(place, m), first, place + '/12');
    ok(app.detailHTML(place, app.selectionOf(place, m), m).includes('<h1>'), place + ' paints');
  }
  global.ui.sel.history = '42';
  eq(app.selectionOf('history', m), '42', 'a page of jobs keeps the number of a job that is in no row');
  global.ui.sel = keep;
});

test('a problem of a job in the group Not known shows in its job view, not two times in the list', () => {
  const m = modelOf(repo(true));
  ok(m.lists.problems.some(p => p.issue === 46), 'the job has a problem');
  eq(app.problemRows(m).some(p => p.issue === 46), false, 'it is no row of Problems');
  ok(app.detailHTML('jobs', '46', m).includes('What is wrong'), 'its job view says it');
  const row = app.problemRows(m).find(p => p.issue === 47);
  ok(row, 'a job in another group with a status that was refused is a row of Problems');
  ok(app.detailHTML('jobs', row.id, m).includes('data-a="pick" data-v="47"'), 'with the way to its job');
});

test('a building job names its work type from the registry, and its key when the registry is Not known', () => {
  const at = withRegistry => {
    const e = repo(withRegistry), j = e.jobs.find(x => x.issue === 47);
    j.labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
    j.events = [{ kind: 'started', worker: 'builder', workType: 'claude-code-pc-builder', round: 1, at: '2026-11-28T11:40:00Z', state: 'running', session: null }];
    return groupOf(jobsOf(e), 'work').rows.find(r => r.id === '47');
  };
  eq(at(true).small, 'Claude Code builder on the PC runs', 'the name of the registry');
  eq(at(true).side, '20 min', 'the time to the read, not to now');
  eq(at(false).small, 'claude-code-pc-builder runs', 'never a guessed name');
});

test('Find a job: a word, an item, a number, a pull request, a state, a round, a builder and a risky path', () => {
  const entry = repo(true), board = app.boardOf(entry);
  const find = q => app.searchJobs(board, q, entry).map(v => v.issue).sort();
  eq(find('summary'), [42], 'a word of the title');
  eq(find('sf-demo-3'), [44], 'the item, in any case');
  eq(find('#45'), [45], 'the issue number');
  eq(find('#52'), [44], 'the pull request number');
  eq(find('waits for you'), [44], 'what waits for you');
  eq(find('risky path'), [42], 'a risk label');
  eq(find('round 2'), [42], 'the round');
  entry.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  eq(app.searchJobs(app.boardOf(entry), 'builder on the pc', entry).map(v => v.issue), [47], 'the name of its builder in the registry');
  eq(find('  '), [], 'nothing for nothing');
  eq(app.searchJobs(app.boardOf(SAMPLE.repositories[1]), 'x').length, 0, 'no read, no result');
});

// ---- tables ------------------------------------------------------------------------------

test('the Backlog has the jobs that did not start, newest first, and says the item files are Not known yet', () => {
  const groups = app.backlogGroups(modelOf(repo(true)));
  eq(groups.map(g => [g.title, idsOf(g)]), [['To sort', ['49']], ['Ready', ['45']], ['Item files', []]], 'groups');
  ok(app.listHTML(groups, null, 50).includes(global.NOT_KNOWN_YET.backlog), 'the item files with no job ticket are Not known yet');
  const none = repo(true);
  none.jobs = none.jobs.filter(j => ![45, 49].includes(j.issue));
  eq(app.backlogGroups(modelOf(none))[0].note, 'No job waits here.', 'no job');
  const failed = app.backlogGroups(modelOf(SAMPLE.repositories[1]));
  eq([failed.length, failed[0].note.startsWith('Not known. ')], [1, true], 'a failed read: Not known, never an empty backlog');
});

test('a list shows 50 rows of a group, and Show more shows the next ones', () => {
  const g = [{ key: 'ready', title: 'Ready', rows: Array.from({ length: 120 }, (_, i) => ({ id: String(i), name: 'Job ' + i, small: '', side: '' })) }];
  const rows = shown => app.listHTML(g, '3', shown).split('data-a="pick"').length - 1;
  eq([rows(50), rows(100), rows(150)], [50, 100, 120], 'the rows');
  ok(app.listHTML(g, '3', 50).includes('<span>120</span>'), 'the heading counts all of them');
  ok(app.listHTML(g, '3', 100).includes('Show 50 more'), 'more rows are left');
  eq(app.listHTML(g, '3', 150).includes('data-a="more"'), false, 'no row is left');
  eq(app.listHTML(g, '3', 50).split('aria-current="true"').length - 1, 1, 'one selected row');
});

test('History lists the merged and stopped jobs, with the merge time from the pull request', () => {
  const rows = app.historyRows(app.boardOf(repo(true)));
  eq(rows.map(r => [r.issue, r.result, r.mergedAt]), [[48, 'Stopped', null], [43, 'Merged', '2026-11-28T10:14:00Z']].sort((a, b) => b[0] - a[0]), 'rows');
});

test('a merged job with no merged pull request in the read shows its merge time as Not known, a stopped one with no time', () => {
  // Measured in factory-sandbox (SF-APP-MOCKUP-1): a merged job ticket whose
  // pull request does not say Closes #<issue>. "None" would say it never merged.
  const entry = repo(true);
  entry.pullRequests = entry.pullRequests.filter(p => p.number !== 51);
  eq(app.historyRows(app.boardOf(entry)).find(r => r.issue === 43).mergedAt, null, 'no merge time in the read');
  const groups = app.historyGroups(modelOf(entry));
  eq(groups.map(g => [g.title, idsOf(g)]), [['All jobs', ['activity']], ['Merged, time Not known', ['43']], ['Stopped', ['48']]], 'the groups');
});

test('History has the merged jobs of each day, newest first, and a failed read is Not known', () => {
  const entry = repo(true);
  const more = (issue, at) => {
    const j = JSON.parse(JSON.stringify(entry.jobs.find(x => x.issue === 43)));
    Object.assign(j, { issue, pullRequest: { result: 'one', number: issue + 500 }, status: { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null } });
    entry.jobs.push(j);
    entry.pullRequests.push(Object.assign({}, entry.pullRequests.find(p => p.number === 51), { number: issue + 500, closesIssues: [issue], mergedAt: at }));
  };
  more(60, '2026-11-27T15:00:00Z');
  more(61, '2026-11-27T17:00:00Z');
  const days = app.historyGroups(modelOf(entry)).filter(g => g.key === 'day');
  eq(days.map(g => [g.title, idsOf(g)]), [['Today', ['43']], ['Friday, November 27', ['61', '60']]], 'the days');
  const failed = app.historyGroups(modelOf(SAMPLE.repositories[1]));
  eq([failed.length, failed[0].note.startsWith('Not known. ')], [1, true], 'Not known, never "No job ended"');
});

test('the job view says the state under its title, and marks the step', () => {
  const m = modelOf(repo(true)), html = app.detailHTML('jobs', '44', m);
  ok(html.includes('<span class="state you">Waits for you</span><span>Job 44</span>'), 'the state and the number');
  ok(/<li class="s-wait"[^>]*><b>CI<\/b><span>Waits for you<\/span>/.test(html), 'the step that waits');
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

// ---- a part whose own read failed (SF-APP-ACTIVITY-NOT-KNOWN-1, SF-APP-PULLS-HEADING-1, SF-APP-ITEM-WORDS-1) ----

test('Activity says that the merges are Not known, with why, when the read of the pull requests failed', () => {
  const page = change => { const e = repo(true); change(e); return app.detailHTML('history', 'activity', modelOf(e)); };
  const failed = page(e => { e.pullRequests = null; e.reads.pullRequests = { result: 'failed', readAt: e.readAt, reason: 'GitHub answered HTTP 502.' }; });
  ok(failed.includes('The merges: Not known') && failed.includes('GitHub answered HTTP 502.'), 'Not known, with why');
  ok(/The guard|Job #/.test(failed), 'the changes of the jobs still show');
  ok(!page(() => { }).includes('The merges: Not known'), 'a read that worked');
  const none = page(e => { e.pullRequests = []; e.jobs.forEach(j => { j.status = { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null }; }); });
  ok(none.includes('The app read no change of a job and no merge.') && !none.includes('The merges: Not known'), 'a read with no merge');
  const nothing = page(e => { e.pullRequests = null; e.jobs.forEach(j => { j.status = { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null }; }); });
  ok(nothing.includes('The merges: Not known') && !nothing.includes('no merge'), 'no status comment and a failed read: nothing says that there is no merge');
});

test('Repository does not call a pull request one of a job ticket when the job tickets were not read', () => {
  const e = repo(true);
  ok(app.detailHTML('settings', 'repository', modelOf(e)).includes('<h2>Open pull requests of job tickets: 2</h2>'), 'a read that worked');
  e.jobs = null;
  e.reads.issues = { result: 'failed', readAt: e.readAt, reason: 'GitHub answered HTTP 403.' };
  const html = app.detailHTML('settings', 'repository', modelOf(e));
  ok(html.includes('<h2>Open pull requests: 2</h2>') && html.includes('Pull request 50'), 'the pull requests still show');
  ok(html.includes('Their job tickets: Not known') && html.includes('GitHub answered HTTP 403.'), 'and what is not known, with why');
  ok(!html.includes('of job tickets'), 'nothing says that they are of job tickets');
  e.pullRequests = [];
  ok(!app.detailHTML('settings', 'repository', modelOf(e)).includes('No pull request of a job ticket is open.'), 'also with no pull request');
});

test('a status comment that the app cannot read is the problem of the job, in both views, and no comment is none', () => {
  const part = (change, details) => { const e = repo(true), j = e.jobs.find(x => x.issue === 42); change(j); return (app.detailHTML('jobs', '42', modelOf(e, { details })).match(/<h2>What is wrong<\/h2>(.*?)<\/section>/) || ['', ''])[1]; };
  for (const details of [false, true]) {
    const refused = part(j => { j.status = { result: 'not-known', document: null, reason: 'The status block is not valid JSON.', commentLink: null, updatedAt: null }; }, details);
    ok(refused.includes('The status is Not known.') && refused.includes('The status block is not valid JSON.'), 'a comment that the app cannot read: ' + refused);
    eq(part(j => { j.status = { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null }; }, details), '', 'no comment');
    eq(part(j => { j.status.document.item = null; }, details), '', 'a comment that was read');
  }
});

// ---- Settings, from the registry and the settings file ---------------------------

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
  eq(by['Who merges'], SETTINGS.factoryMergesByItself ? 'The factory merges, when the guard allows it' : 'You', 'who merges');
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

test('the CI runners come from the settings file, each with its GitHub name, and a label the app does not know has no kind', () => {
  const entry = repo(true);
  const value = () => app.settingsRows(entry).rows.find(r => r[2] === 'ciRunners')[1];
  eq(value(), ['Standard GitHub-hosted runners (ubuntu-latest)'], 'a standard runner');
  entry.settings.document.ciRunners = ['self-hosted', 'big-linux-16'];
  eq(value(), ['Self-hosted runners (self-hosted)', 'Kind of runner: Not known (big-linux-16)'], 'a self-hosted runner, and a label that can be a larger runner');
  eq(app.settingSummary('ci-runners', modelOf(entry)), 'Self-hosted runners, Kind of runner: Not known', 'the list says it too');
});

test('Rules says where a builder may run, beside the places and in the rule of the choice', () => {
  // Fix round: a table turned into rows, and its column heading was lost.
  const html = app.detailHTML('settings', 'rules', modelOf(repo(true)));
  ok(html.includes("The builder must also run where the settings file lets the job&#39;s complexity run."), 'the rule');
  const rows = html.match(/<h2>Complexity of a job<\/h2>([\s\S]*?)<\/section>/)[1].split('<div class="set').slice(1).filter(x => !x.startsWith('s"'));
  eq(rows.length, 2, 'Simple and Complex');
  for (const r of rows) { ok(/Where a builder may run[\s\S]*Your PC/.test(r.split('class="ctl"')[1]), 'the label is beside the places: ' + r); }
});

test('a sentence beside a value of the settings file says only what the file does', () => {
  // No code of the factory makes the first forms true ("Each release goes to
  // this repository"): the factory starts no release, and routing keeps no slot.
  for (const f of ['ciRunners', 'release.workflow', 'release.publicRepository', 'laterVersionBuilderShare']) {
    ok(/^The settings file /.test(global.SETTING_PLACES[f][1]), f + ': ' + global.SETTING_PLACES[f][1]);
  }
  eq(/Each release goes/.test(app.detailHTML('settings', 'repository', modelOf(repo(true)))), false, 'Repository');
});

// ---- the job view, the search and the parts that open ------------------------------------

// SF-APP-DESIGN-A-1, the owner's decision of 2026-12-31: the table "Checks
// before the merge" is gone. The step boxes have the answers.
test('the step boxes have the answer of the review, of CI and of the merge, and Not known without one', () => {
  const entry = repo(true);
  const board = app.boardOf(entry);
  const boxes = v => [...app.stepsHTML(v).matchAll(/<li class="([^"]*)"[^>]*><b>([^<]*)<\/b><span>([^<]*)</g)].map(x => [x[2], x[3], /s-bad/.test(x[1])]);
  // The answers are about commit a, the head of the pull request, except where a case says so.
  const of = (labels, more, runs, pull) => { const e = repo(true), j = e.jobs.find(x => x.issue === 42), p = e.pullRequests.find(x => x.number === 50); Object.assign(p, { ciResultRuns: runs === undefined ? [] : runs, headCommit: 'a'.repeat(40), state: labels[0] === 'factory:merged' ? 'merged' : 'open' }, pull); if (pull === null) { j.pullRequest = { result: 'none', number: null }; } j.labels = labels; Object.assign(j.status.document, more); return boxes(app.boardOf(e).jobs.find(v => v.issue === 42)); };
  const ship = { verdict: 'ship', commit: 'a'.repeat(40), link: 'https://github.com/contoso/target/issues/42' }, back = Object.assign({}, ship, { verdict: 'fix' });
  const ci = result => ({ result, commit: 'a'.repeat(40), link: 'https://github.com/contoso/target/actions/runs/1' });
  eq(of(['factory:merged'], { state: 'merged', review: ship, ciResult: ci('passed') }), [['Sort', 'Done', false], ['Build', 'Done', false], ['Review', 'SHIP', false], ['CI', 'Passed', false], ['Merge', 'Merged', false]], 'a merged job');
  eq(of(['factory:ci', 'round:2'], { state: 'ci', review: ship, ciResult: ci('failed') })[3], ['CI', 'Failed', true], 'a CI result that failed');
  const again = [{ status: 'in_progress', conclusion: null, commit: 'a'.repeat(40), link: null, completedAt: null }];
  eq(of(['factory:ci', 'round:2'], { state: 'ci', review: ship, ciResult: ci('failed') }, again)[3], ['CI', 'Now', false], 'the workflow runs again: the old answer is no answer now');
  eq(of(['factory:building', 'round:2'], { state: 'building', review: back, ciResult: null })[2], ['Review', 'FIX FIRST', true], 'the builder fixes the findings');
  eq(of(['factory:merged'], { state: 'merged', review: null, ciResult: null }).slice(2), [['Review', 'Not known', true], ['CI', 'Not known', true], ['Merge', 'Merged', false]], 'a merged job whose status gives no answer');
  eq(boxes(board.jobs.find(v => v.issue === 43)).pop(), ['Merge', 'Merged', false], 'the merged job of the sample');
  // An answer about another commit is no answer (review of 2026-12-31).
  const pushed = { headCommit: 'b'.repeat(40) }, run = { status: 'completed', conclusion: 'success', commit: 'b'.repeat(40), link: null, completedAt: '2026-11-28T11:50:00Z' };
  eq(of(['factory:ci', 'round:2'], { state: 'ci', review: ship, ciResult: ci('passed') }, [], pushed).slice(2, 4), [['Review', 'New review needed', true], ['CI', 'New CI run needed', false]], 'a new commit after both answers');
  eq(of(['factory:ci', 'round:2'], { state: 'ci', review: ship, ciResult: ci('failed') }, [Object.assign({}, again[0], { commit: pushed.headCommit })], pushed).slice(2, 4), [['Review', 'New review needed', true], ['CI', 'Now', false]], 'a new commit, and its CI run works');
  eq(of(['factory:ci', 'round:2'], { state: 'ci', review: ship, ciResult: ci('failed') }, [run], pushed)[3], ['CI', 'Now', false], 'the run of the new commit ended, and the status is older');
  eq(of(['factory:ci', 'round:2'], { state: 'ci', review: ship, ciResult: ci('failed') }, null, pushed)[3], ['CI', 'Now', false], 'the runs were not read: no claim that one is needed');
  eq(of(['factory:ci', 'round:2', 'factory:needs-owner'], { state: 'ci', review: ship, ciResult: ci('passed') }, [], pushed)[3], ['CI', 'New CI run needed', true], 'the job waits for the owner');
  eq(of(['factory:ci', 'round:2'], { state: 'ci', review: ship, ciResult: ci('failed') }, [], { headCommit: null }).slice(2, 4), [['Review', 'Not known', true], ['CI', 'Now', false]], 'the head was not read');
  eq(of(['factory:ci', 'round:2'], { state: 'ci', review: Object.assign({}, ship, { commit: null }), ciResult: ci('passed') })[2], ['Review', 'Not known', true], 'an answer with no commit');
  eq(of(['factory:building', 'round:2'], { state: 'building', review: back, ciResult: null }, [], pushed)[2], ['Review', 'New review needed', false], 'the builder pushed after the findings');
  eq(of(['factory:building', 'round:2'], { state: 'building', review: back, ciResult: null }, [], null)[2], ['Review', 'Last answer: FIX FIRST', true], 'no pull request yet: the last answer');
  eq(of(['factory:building', 'round:2'], { state: 'building', review: ship, ciResult: ci('failed') })[3], ['CI', 'Failed', true], 'CI failed, and the builder works on it');
  // A job that stopped has its last answers, and no box of it is green.
  eq(of(['factory:stopped'], { state: 'stopped', review: ship, ciResult: ci('failed') }), [['Review', 'Last answer: SHIP', false], ['CI', 'Last answer: Failed', true]], 'a stopped job');
  const stopped = repo(true).jobs.find(x => x.issue === 42);
  stopped.labels = ['factory:stopped'];
  eq(/s-done/.test(app.stepsHTML(app.jobView(stopped, repo(true).pullRequests))), false, 'a stopped job: no green box');
  // Merged needs the merged pull request, or the record of the merge.
  const m = (more, pull) => of(['factory:merged'], Object.assign({ state: 'merged', review: ship, ciResult: ci('passed') }, more), [], pull)[4];
  const record = { merge: { commit: 'a'.repeat(40), reviewLink: ship.link, ciRunLink: ship.link } };
  eq(m({}, { state: 'open' }), ['Merge', 'Not known', true], 'the label alone, and an open pull request');
  eq(m(record, { state: 'open' }), ['Merge', 'Not known', true], 'a record, and an open pull request: they do not agree');
  eq(m({}, null), ['Merge', 'Not known', true], 'the label alone, and no pull request');
  eq(m(record, null), ['Merge', 'Merged', false], 'the record of the merge');
  eq(of(['factory:merged'], Object.assign({ state: 'merged', review: ship, ciResult: ci('passed') }, record), [], { headCommit: 'b'.repeat(40) })[2], ['Review', 'SHIP', false], 'the commit that merged, not a later one');
  // The security pass stays, as a fact of the details.
  const fact = issue => /<dt>Security pass<\/dt><dd>([^<]*)</.exec(app.detailHTML('jobs', String(issue), modelOf(entry, { details: true })))[1];
  eq([fact(42), fact(43), fact(45)], ['None yet', 'Not needed', 'Not known'], 'the security pass');
});

test('a job with the label Merged and no proof of a merge says so on each page, and is in no count of merged jobs', () => {
  const e = repo(true), job = e.jobs.find(j => j.issue === 43), pull = e.pullRequests.find(p => p.number === 51);
  Object.assign(pull, { state: 'open', mergedAt: null });
  const m = modelOf(e), html = app.detailHTML('jobs', '43', m);
  ok(html.includes('The merge is Not known.') && html.includes('The labels say Merged. The pull request is open.'), 'What is wrong: ' + html);
  ok(html.includes('<span class="state you">Merge: Not known</span>'), 'the state');
  eq(app.historyRows(m.board).find(v => v.issue === 43).result, 'Merge: Not known', 'the result');
  ok(app.historyGroups(m).some(g => g.title === 'Merge: Not known' && idsOf(g).includes('43')), 'History');
  ok(/<dt>Merged<\/dt><dd>0<\/dd><dt>Merge: Not known<\/dt><dd>1<\/dd>/.test(app.detailHTML('history', 'activity', m)), 'the counts');
  eq(m.lists.problems.some(p => p.issue === 43), false, 'a closed issue is history');
  job.open = true;
  eq(modelOf(e).lists.problems.filter(p => p.issue === 43).map(p => p.text), ['Job #43: the merge is Not known. The labels say Merged. The pull request is open.'], 'an open issue is in Problems');
  const words = change => { const x = repo(true), j = x.jobs.find(y => y.issue === 43); change(x, j); return app.boardOf(x).jobs.find(y => y.issue === 43).mergeDoubt; };
  ok(/closed, and not merged\.$/.test(words(x => { Object.assign(x.pullRequests.find(p => p.number === 51), { state: 'closed', mergedAt: null }); })), 'a closed pull request');
  ok(/could not read the pull request/.test(words((x, j) => { x.pullRequests = null; j.status.document.merge = null; })), 'a failed read');
  ok(/has no pull request/.test(words((x, j) => { j.pullRequest = { result: 'none', number: null }; j.status.document.merge = null; })), 'no pull request');
  eq(words(() => { }), null, 'a merge with its proof');
});

test('the security pass in the details follows the head commit too', () => {
  const said = (labels, commit, head) => { const e = repo(true), j = e.jobs.find(x => x.issue === 42), p = e.pullRequests.find(x => x.number === 50); j.labels = labels.concat('risk:src'); j.status.document.security = { needed: true, verdict: 'pass', commit, link: null }; p.headCommit = head; return app.securityWords(app.jobView(j, e.pullRequests)); };
  const a = 'a'.repeat(40), b = 'b'.repeat(40);
  eq(said(['factory:ci'], a, a), 'PASS', 'the head');
  eq(said(['factory:ci'], a, b), 'New security pass needed', 'another commit');
  eq(said(['factory:ci'], a, null), 'Last answer: PASS, commit aaaaaaa', 'a head that was not read');
  eq(said(['factory:stopped'], a, a), 'Last answer: PASS, commit aaaaaaa', 'a stopped job');
});

test('a job at CI says in its row and in The worker now what its CI result is, and what comes next', () => {
  const at = (result, commit, runs, review) => { const e = repo(true), j = e.jobs.find(x => x.issue === 42), p = e.pullRequests.find(x => x.number === 50); j.labels = ['factory:ci', 'round:3']; Object.assign(j.status.document, { state: 'ci', review: review || { verdict: 'ship', commit: 'a'.repeat(40), link: null }, ciResult: { result, commit, link: null } }); Object.assign(p, { headCommit: 'a'.repeat(40), ciResultRuns: runs || [] }); const v = app.jobView(j, e.pullRequests); return [app.ciRowWords(v), app.nextWords(v, null)]; };
  const a = 'a'.repeat(40), b = 'b'.repeat(40), waits = 'The job waits for its CI result.';
  // A CI failure keeps the round, also round 3 (Get-SfNextStep, back-to-builder).
  eq(at('failed', a), ['CI result failed', 'The CI result failed. Next, the coordinator starts the builder again.'], 'failed');
  eq(at('passed', a), ['CI result passed', 'The CI result passed. Next, the guard checks the merge.'], 'passed');
  // With no SHIP on the head, the step table asks no guard: the job waits for the owner.
  const steps = fs.readFileSync(path.join(REPO, 'src/SoftwareFactory/Private/steps/Get-SfNextStep.ps1'), 'utf8');
  ok(steps.includes("if ($rv.Verdict -ne 'ship') { return (& $notKnown 'Not known: the head commit has no SHIP verdict.') }"), 'the rule of the step table');
  const after = (verdict, commit) => at('passed', a, [], { verdict, commit, link: null })[1];
  const none = 'The CI result passed. The head commit has no SHIP. At its next run, the coordinator makes the job wait for you.';
  eq([after('ship', b), after('fix', a), after('none', null)], [none, none, none], 'a SHIP on another commit, FIX FIRST, and no review');
  const unread = 'The CI result passed. The app does not know if the reviewer passed the head commit.';
  eq([after('ship', null), after('not-known', a)], [unread, unread], 'a review that the app cannot place');
  eq(at('failed', b), ['Waits for its CI result', waits], 'an answer about another commit');
  eq(at('passed', null), ['CI result: Not known', waits], 'an answer with no commit');
  // The runs on the head are newer than the status, by the coordinator's rule
  // (Get-SfCiResultOnCommit).
  const run = (status, conclusion, commit) => ({ status, conclusion, commit: commit || a, link: null, completedAt: null });
  const bad = run('completed', 'failure'), good = run('completed', 'success'), runs = run('queued', null);
  eq(at('failed', a, [runs])[0], 'The CI workflow runs', 'the workflow runs again');
  eq(at('running', a, [bad]), at('failed', a), 'CI failed after the status was written');
  eq(at('none', null, [good, good]), at('passed', a), 'CI passed after the status was written');
  eq(at('passed', a, [good, runs, bad])[0], 'CI result failed', 'one failed run is a fail');
  eq(at('passed', a, [good, runs])[0], 'The CI workflow runs', 'one run did not end');
  eq(at('passed', a, [good, run('completed', 'cancelled')])[0], 'CI result: Not known', 'a run with another end');
  eq(at('passed', a, [run('odd', 'success')])[0], 'CI result: Not known', 'a run in a state that the app does not know');
  eq(at('none', null, [run('completed', 'success', b)])[0], 'Waits for its CI result', 'a run on another commit');
});

test('a row that says nothing does not show, and a row that acts or is Not known does', () => {
  const page = (key, change, reg) => { const e = repo(true); change(e.settings.document, e); if (reg) { e.registry = { result: 'ok', document: { schemaVersion: 1, workTypes: reg }, reason: null }; e.reads.registry = { result: 'ok', readAt: e.readAt, reason: null }; } return app.detailHTML(key === 'releases' ? 'releases' : 'settings', key, modelOf(e)); };
  const has = (html, words) => html.includes('<b>' + words + '</b>');
  const other = [{ key: 'actions-coordinator', on: true }], routine = [{ key: 'routines-coordinator', on: true }];
  for (const key of ['releases', 'repository']) {
    eq([undefined, null, 'contoso/public', 7].map(v => has(page(key, s => { s.release.publicRepository = v; }), 'Public repository')), [false, false, true, true], key + ': the public repository');
  }
  eq([undefined, [], 7].map(v => has(page('releases', s => { s.release.laterSteps = v; }), 'Later release steps')), [false, false, true], 'the later steps');
  ok(has(page('releases', () => { }), 'Release workflow'), 'a set value that nothing uses keeps its row');
  const lock = (issue, reg) => has(page('connections', s => { s.coordinator = { lockIssue: issue }; }, reg), 'Lock issue of the coordinator');
  eq([lock(undefined, other), lock(12, other), lock(undefined, routine), lock(undefined, [Object.assign({}, routine[0], { on: false })]), lock('x', other)], [false, true, true, false, true], 'the lock issue: hidden only when no coordinator needs it');
  const unread = repo(true);
  delete unread.settings.document.coordinator;
  unread.registry = { result: 'failed', document: null, reason: 'GitHub answered HTTP 502.' };
  unread.reads.registry = { result: 'failed', readAt: unread.readAt, reason: 'GitHub answered HTTP 502.' };
  ok(has(app.detailHTML('settings', 'connections', modelOf(unread)), 'Lock issue of the coordinator'), 'the registry was not read: the row shows');
  eq([undefined, 'eastus2', 7].map(v => has(page('connections', s => { s.coordinator = { azureRegion: v }; }, other), 'Azure region of the coordinator')), [false, true, true], 'the Azure region');
  // The coordinator stops its whole run for a missing region or lock issue
  // (Get-SfCoordinatorSettingsProblem), so a needed one shows, and says so.
  const NEED = 'The factory needs this value.', azure = on => [{ key: 'azure-functions-coordinator', on }];
  const row = (html, words) => (html.split('<div class="set').find(x => x.includes('<b>' + words + '</b>')) || '');
  const region = (call, reg) => row(page('connections', s => { s.mergeCall = call; delete s.coordinator; }, reg), 'Azure region of the coordinator');
  for (const html of [region('azure-functions', other), region('owner-command', azure(true)), region('owner-command', azure(undefined))]) { ok(html.includes(NEED) && html.includes('Not set') && !html.includes('Not used'), 'a region that is needed: ' + html); }
  eq([region('owner-command', azure(false)), region('owner-command', other)], ['', ''], 'a region that nothing needs');
  ok(row(page('connections', s => { delete s.coordinator; }, azure(true)), 'Lock issue of the coordinator').includes(NEED), 'the lock issue of the Azure Functions coordinator');
  ok(has(app.detailHTML('settings', 'connections', modelOf(unread)), 'Azure region of the coordinator'), 'the registry was not read: the region shows');
  // The reader refuses a public release step with no public repository.
  for (const key of ['releases', 'repository']) {
    const at = repository => row(page(key, s => { s.release.publicRepository = null; s.release.laterSteps = [{ name: 'x', repository }]; }), 'Public repository');
    ok(at('public').includes(NEED) && !at('public').includes('Not used'), key + ': a public step needs it: ' + at('public'));
    eq(at('private'), '', key + ': a step in the target does not');
  }
  ok(!page('connections', () => { }, other).includes('<h2>Coordinator</h2>'), 'no heading with nothing under it');
  const record = change => ['The test record check', 'Paths that need no test record', 'Test command of the test record', 'Test files of the test record'].map(w => has(page('safety', change), w));
  eq(record(() => { }), [true, false, false, false], 'the check is off: only the check itself');
  eq(record(s => { s.testRecord = {}; }), [true, true, true, true], 'the check is on');
  eq(record(s => { s.testRecord = null; }), [true, true, true, true], 'a check that the app cannot read');
  eq(page('rules', s => { delete s.versionLimits; delete s.laterVersionBuilderShare; }).includes('Version rules'), false, 'no version limit');
  const one = page('rules', s => { s.versionLimits = { patch: { mustItems: 15 } }; });
  eq([one.includes('Must items</th>'), one.includes('Items that owe a paid test')], [true, false], 'one version limit');
});

test('Connections says the time of the read one time at the top, and the read is a row only when it is Not known', () => {
  const entry = repo(true), page = extra => app.detailHTML('settings', 'connections', modelOf(entry, extra));
  for (const [sourceKind, name] of [['server', 'Start-SfApp on this PC'], ['snapshot', 'The read of GitHub']]) {
    const good = page({ sourceKind });
    eq([good.split('The read of GitHub started at').length, good.includes('<b>' + name + '</b>'), good.includes('<b>Issues</b>')], [2, false, true], name + ': a read that worked');
    ok(good.includes('<p class="intro">The read of GitHub started at ' + app.localTime(entry.readAt, Date.parse('2026-11-28T12:30:00Z'))), name + ': the local time');
  }
  const failed = app.detailHTML('settings', 'connections', modelOf(null, { sourceKind: 'server', list: { result: 'not-known', reason: 'Start-SfApp did not answer.', repositories: [] } }));
  ok(failed.includes('<b>Start-SfApp on this PC</b>') && failed.includes('Start-SfApp did not answer.') && !failed.includes('class="intro"'), 'a source that did not answer: ' + failed);
});

test('the details of a job show the GitHub links, all escaped, and no copy of the labels or of the status comment', () => {
  const entry = repo(true);
  entry.jobs.find(j => j.issue === 42).title = '<img src=x onerror=alert(1)>';
  const html = app.detailHTML('jobs', '42', modelOf(entry, { details: true }));
  ok(html.includes('https://github.com/contoso/target/issues/42'), 'the issue link');
  ok(html.includes('https://github.com/contoso/target/pull/50'), 'the pull request link');
  const gone = ['Stage', 'Where', 'Item', 'Item file', 'Labels', 'Reason', 'GitHub issue', 'Checks before the merge'];
  eq([...html.matchAll(/<(?:h2|h3|dt)>([^<]*)</g)].map(x => x[1]).filter(x => gone.includes(x)), [], 'the parts that the owner removed');
  ok(!html.includes('The security reviewer runs on the head commit.'), 'no reason for a job with no problem');
  eq((html + app.listHTML(jobsOf(entry), '42', 50)).includes('<img'), false, 'no tag from a title');
  ok(/<button[^>]*data-a="details" aria-expanded="true">Hide details<\/button>/.test(html), 'the details have their way back');
});

test('every part that opens has its button, and Escape closes the one on top', () => {
  // Review round 1: the message after the pause answer is a part too (Close and Escape).
  eq(Object.keys(global.PARTS).sort(), ['detail', 'details', 'event', 'pause', 'picker', 'search', 'toast', 'type', 'values'], 'the parts');
  for (const id of ['event', 'type', 'search', 'toast']) { eq(global.PARTS[id].button, 'Close', id + ' only shows information'); }
  eq(global.PARTS.picker.button, 'Cancel', 'the picker holds a choice');
  eq([global.PARTS.details.button, global.PARTS.values.button], ['Hide details', 'Show fewer'], 'the details, and a long list');
  const m = modelOf(repo(true), { type: 'claude-code-pc-builder' });
  ok(/<button[^>]*data-close="type"[^>]*>Close<\/button>/.test(app.detailHTML('settings', 'work-types', m)), 'the button of a work type');
  const search = q => app.searchHTML(app.searchJobs(m.board, q, m.entry), q, false, false, app.searchFacts(m.board, m.entry, q), m, null, 50);
  ok(/<button[^>]*data-close="search"[^>]*>Close<\/button>/.test(search('input')), 'the search button');
  ok(/<button[^>]*data-close="search"[^>]*>Close<\/button>/.test(search('zzz')), 'the search button with no result');
  eq(app.keyAction(['details', 'pause'], 'Escape'), 'pause', 'the top part');
});

test('the top bar offers Pause only when Start-SfApp serves the page, and the foot says the pause is Not known', () => {
  const m = kind => modelOf(repo(true), { sourceKind: kind });
  ok(/data-open="pause"/.test(app.toolsHTML(m('server'))), 'the Pause button');
  ok(app.footHTML(m('server')).includes('Pause: Not known'), 'the pause state is Not known before an action');
  eq(/data-open="pause"/.test(app.toolsHTML(m('snapshot')) + app.detailHTML('settings', 'pause', m('snapshot'))), false, 'no Pause for a snapshot file');
  eq(app.bandsHTML(m('server')), '', 'no band while the pause is Not known');
  for (const [tried, why] of [[false, 'Not read yet'], [true, 'Not read after the last action']]) {
    const x = modelOf(repo(true), { sourceKind: 'server', pauseTried: tried });
    ok(app.footHTML(x).includes('Pause: Not known. ' + why + '.'), 'the foot: ' + why);
    eq(app.settingSummary('pause', x), 'Not known. ' + why, 'the list of Settings');
    ok(app.detailHTML('settings', 'pause', x).includes('<b>The pause: Not known</b><p>' + why + '.'), 'the part');
  }
  const known = modelOf(repo(true), { sourceKind: 'server', paused: false, pauseTried: true });
  ok(!/Not read/.test(app.footHTML(known) + app.settingSummary('pause', known) + app.detailHTML('settings', 'pause', known)), 'a pause that is known has no such words');
  const paused = modelOf(repo(true), { sourceKind: 'server', paused: true });
  ok(app.bandsHTML(paused).includes('The factory is paused.') && /data-open="pause">Remove the pause</.test(app.bandsHTML(paused)), 'the band, with the way to end the pause');
});

test('the top bar has the count of Your actions at Jobs, and says Not known when the jobs could not be read', () => {
  ok(/aria-current="page">Backlog</.test(app.navHTML('backlog', 4)), 'the current page');
  ok(app.navHTML('jobs', 4).includes('<span class="n" title="Your actions">4<'), 'the count');
  eq(/class="n"/.test(app.navHTML('jobs', 0)), false, 'no mark when nothing waits');
  const none = app.navHTML('jobs', null);
  ok(none.includes('<span class="sr"> Your actions: Not known</span>'), 'Not known has its words');
  eq(/>0<|>null<|>undefined</.test(none), false, 'never 0 for a count that is Not known');
  const reads = e => app.settingSummary('connections', modelOf(e));
  // Fix round: "Each read passed" stood beside a pause that nobody read.
  eq([reads(repo(false)), reads(repo(true))], ['1 Not known', '5 reads passed, pause not read'], 'the failed read of the registry counts at Connections');
  eq([true, false].map(paused => app.settingSummary('connections', modelOf(repo(true), { paused }))), ['5 reads passed', '5 reads passed'], 'the pause is known');
});

/* SF-APP-DESIGN-A-1, the owner's decision of 2026-12-31: a part that can only
 * say "Not known yet" does not show. Each one keeps its open item. */
test('no page has a part that can only say Not known yet', () => {
  const m = modelOf(repo(true)), gone = /Not known yet|Trends|Time to merge|Branches|Worktrees|Sign-ins|Checks before a release|Released versions|\bSF-APP-/i;
  let n = 0;
  for (const p of global.PLACES) {
    for (const id of app.groupsOf(p.key, m).flatMap(g => g.rows).map(r => r.id)) {
      const html = app.listHTML(app.groupsOf(p.key, m), id, 50) + app.detailHTML(p.key, id, m) + app.footHTML(m);
      ok(!gone.test(html), p.key + ' ' + id + ': ' + (html.match(gone) || [''])[0]);
      n++;
    }
  }
  ok(n > 20, 'pages: ' + n);
  eq(Object.keys(global.NOT_KNOWN_YET), ['backlog', 'releaseButton'], 'the sentences that stay');
  ok(app.listHTML(app.groupsOf('backlog', m), null, 50).includes(app.esc(global.NOT_KNOWN_YET.backlog)), 'the Backlog says that it is not the item files');
});

test('Releases has no button that starts a release, and says what the owner does', () => {
  const html = app.detailHTML('releases', 'version-in-work', modelOf(repo(true)));
  eq(/<button[^>]*>Release</.test(html), false, 'no button that does nothing');
  ok(html.includes(app.esc(global.NOT_KNOWN_YET.releaseButton)), 'what the owner does');
});

run('app console');
