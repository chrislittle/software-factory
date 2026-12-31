/* One job from its start to its merge (SF-APP-ONE-JOB-1, design section 11).
 *
 * The data is the first real job (tests/fixtures/job-events/job-11.json), with
 * its times kept and every name replaced. tests/unit/AppJobEvents.Tests.ps1
 * holds the events of that fixture to its comments, so this file shows what
 * the factory really reads.
 *
 * What it holds:
 * - the steps mark one step, in the warn colour when the owner must act,
 *   and marks none when the state is Not known;
 * - the worker now, its session link, what comes next, and that nothing waits
 *   for the owner;
 * - what happened, newest first, in the time of the PC;
 * - untrusted text is escaped, and only the strict session address is a link;
 * - the page reads again by itself: how often, never two reads at once, never
 *   beside an owner action, and a failed read keeps the last good view with
 *   its age and says so.
 */
'use strict';
process.env.TZ = 'America/New_York';
const fs = require('fs');
const path = require('path');
const { liftPage, liftConst, modelOf, test, eq, ok, run, REPO } = require('./_harness');

const PAGE = 'src/app/index.html';
const app = liftPage(PAGE).app;
const JOB = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/job-events/job-11.json'), 'utf8'));
const REGISTRY = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/work-types.json'), 'utf8'));
const HEAD = JOB.events[JOB.events.length - 1].commit;
const NOW = Date.parse('2026-12-30T21:20:00Z');
const LINK = 'https://claude.ai/code/session_Example01ABCDEF';
const copy = x => JSON.parse(JSON.stringify(x));
const text = html => html.replace(/<[^>]*>/g, ' ').replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/\s+/g, ' ').trim();
const count = (s, part) => s.split(part).length - 1;

/* The entry of the real job: labels, its events and its pull request. */
function entryOf(o) {
  const p = Object.assign({ labels: ['factory:ci', 'round:2', 'worker:claude-cloud-builder'], events: copy(JOB.events), open: true, doc: null, merged: null, ci: [] }, o);
  // A merge command counts only with a CI result that passed on the head commit.
  if (!o.ci && !p.merged && p.doc && p.doc.ownerMerge && p.doc.ownerMerge.commit === HEAD) { p.ci = [{ status: 'completed', conclusion: 'success', commit: HEAD, link: null, completedAt: null }]; }
  const reads = {};
  for (const k of ['issues', 'pullRequests', 'settings', 'registry', 'ciResultRuns']) { reads[k] = { result: 'ok', reason: null }; }
  return {
    repository: 'contoso/target', readAt: p.readAt || '2026-12-30T21:19:55Z', gitHubRequests: 'requests' in p ? p.requests : 40, reads,
    jobs: [{ issue: 11, pullRequest: 'own' in p ? p.own : { result: 'one', number: 12 }, title: JOB.title, link: 'https://github.com/contoso/target/issues/11', open: p.open, labels: p.labels, updatedAt: '2026-12-30T21:12:19Z', events: p.events,
      status: p.doc ? { result: 'ok', reason: null, document: p.doc, commentLink: null, updatedAt: null } : { result: 'none', reason: null, document: null, commentLink: null, updatedAt: null } }],
    leftOutIssues: [], pullRequests: [{ number: 12, title: 'x', link: 'https://github.com/contoso/target/pull/12', state: p.merged ? 'merged' : 'open', draft: false, headCommit: HEAD, closesIssues: [11], mergedAt: p.merged, ciResultRuns: p.ci }].concat(p.more || []),
    settings: { result: 'ok', reason: null, document: null }, registry: { result: 'ok', reason: null, document: REGISTRY },
  };
}
const viewOf = o => { const e = entryOf(o); return [app.jobView(e.jobs[0], e.pullRequests, e.repository), e]; };
const COMMAND = 'tools/Merge-SfJob.ps1 -Repository contoso/target -Job 11 -PullRequest 12';
const mergeNow = more => Object.assign({ commit: HEAD, pullRequest: 12, command: COMMAND }, more);
// The job view with Show details open: it holds each part.
const pageOf = (e, more) => app.jobPage(app.jobView(e.jobs[0], e.pullRequests, e.repository), modelOf(app, e, Object.assign({ now: NOW, details: true }, more)));
const panel = (o, demo) => pageOf(entryOf(o), { demo: demo === true });
const simple = o => pageOf(entryOf(o), { details: false });
const steps = o => app.stepsOf(viewOf(o)[0]).steps.map(s => s.label + ' ' + s.state);
const rows = o => { const [v, e] = viewOf(o); return app.historyOf(v, e, NOW); };
const status = more => Object.assign({ schemaVersion: 6, issue: 11, item: 'LC-1', state: 'ci', round: 2, workType: null, needsOwner: false, reason: 'x' }, more);

/* ---- the step bar ---- */

for (const [name, o, want] of [
  ['to sort', { labels: ['factory:to-sort'] }, ['Sort now', 'Build next', 'Review next', 'CI next', 'Merge next']],
  ['ready', { labels: ['factory:ready'] }, ['Sort done', 'Build now', 'Review next', 'CI next', 'Merge next']],
  ['building', { labels: ['factory:building', 'round:1'] }, ['Sort done', 'Build now', 'Review next', 'CI next', 'Merge next']],
  ['review', { labels: ['factory:review', 'round:1'] }, ['Sort done', 'Build done', 'Review now', 'CI next', 'Merge next']],
  ['review that waits for the owner', { labels: ['factory:review', 'round:1', 'factory:needs-owner'] }, ['Sort done', 'Build done', 'Review wait', 'CI next', 'Merge next']],
  ['ci', {}, ['Sort done', 'Build done', 'Review done', 'CI now', 'Merge next']],
  ['ci, and the merge waits for the owner', { doc: status({ ownerMerge: mergeNow() }) }, ['Sort done', 'Build done', 'Review done', 'CI done', 'Merge wait']],
  ['ci, with a merge command that is Not known', { doc: status({ ownerMerge: mergeNow({ command: 'x' }) }) }, ['Sort done', 'Build done', 'Review done', 'CI wait', 'Merge next']],
  ['ci, with a merge command for an older commit', { doc: status({ ownerMerge: mergeNow({ commit: 'b'.repeat(40) }) }) }, ['Sort done', 'Build done', 'Review done', 'CI now', 'Merge next']],
  ['ci, and the pull request is merged', { merged: '2026-12-30T21:12:00Z', doc: status({ ownerMerge: mergeNow() }) }, ['Sort done', 'Build done', 'Review done', 'CI now', 'Merge next']],
  ['ci, with a merge that waits for nobody', { doc: status({ ownerMerge: null }) }, ['Sort done', 'Build done', 'Review done', 'CI now', 'Merge next']],
  ['review, with an old merge record', { labels: ['factory:review', 'round:1'], doc: status({ state: 'review', ownerMerge: { commit: HEAD } }) }, ['Sort done', 'Build done', 'Review now', 'CI next', 'Merge next']],
  ['merged', { labels: ['factory:merged'] }, ['Sort done', 'Build done', 'Review done', 'CI done', 'Merge done']],
  ['stopped', { labels: ['factory:stopped'] }, ['Sort next', 'Build next', 'Review next', 'CI next', 'Merge next']],
  ['two state labels', { labels: ['factory:ci', 'factory:review', 'round:1'] }, ['Sort next', 'Build next', 'Review next', 'CI next', 'Merge next']],
  ['closed at review', { labels: ['factory:review', 'round:1'], open: false }, ['Sort next', 'Build next', 'Review next', 'CI next', 'Merge next']],
]) {
  test('the step bar: ' + name, () => { eq(steps(o), want, 'the steps'); });
}

// SF-APP-DESIGN-A-1: the part "The worker now" said "The merge waits for you"
// below an action that says the same. It shows only when it adds something.
test('a job that is ready to merge: the steps, then the action with its button, then what happened, then the details', () => {
  const html = panel({ doc: status({ ownerMerge: mergeNow() }) });
  const order = ['class="steps"', '<h2>Your action</h2>', 'data-a="copymerge"', '<h2>What happened</h2>', '<h2>Details</h2>', '<h2>On GitHub</h2>'].map(x => html.indexOf(x));
  ok(order.every(i => i > 0), 'each part is there: ' + order);
  eq(order, order.slice().sort((a, b) => a - b), 'the order');
  eq([count(html, '<h2>Your action</h2>'), count(html, 'The worker now')], [1, 0], 'one action, and nothing says it again');
  ok(/<\/ol><div class="one-col"><section class="part you need"><h2>Your action/.test(simple({ doc: status({ ownerMerge: mergeNow() }) })), 'the action is directly below the steps');
});

for (const [name, o, history] of [
  ['a new commit', { doc: status({ ownerMerge: mergeNow({ commit: 'b'.repeat(40) }) }) }, null],
  ['the merge', { merged: '2026-12-30T21:12:00Z', doc: status({ ownerMerge: mergeNow() }) }, 'Merged into main'],
  ['the merge, with the job at Merged', { merged: '2026-12-30T21:12:00Z', labels: ['factory:merged', 'round:2'], doc: status({ state: 'merged', ownerMerge: null }) }, 'Merged into main'],
]) {
  test('after ' + name + ', no part says that the merge waits', () => {
    const [v] = viewOf(o), html = panel(o);
    eq(app.waitsForYou(v), false, 'the one answer');
    ok(!html.includes('Your action') && !html.includes('copymerge') && !/waits for you\./.test(text(html).replace('Nothing waits for you.', '')), 'no box and no wait');
    ok(!history || text(html).includes(history), 'the history');
  });
}

/* Each place of the page that says if a job waits for you, as its own answer:
 * true or false, or null when that place says nothing about this job. */
function waitAnswers(o, change) {
  const e = entryOf(o);
  if (change) { change(e); }
  const board = app.boardOf(e), v = board.jobs[0];
  const m = modelOf(app, e, { now: NOW, details: true });
  const html = app.jobPage(v, m), bar = app.stepsOf(v), now = nowPart(html);
  return {
    rule: app.waitsForYou(v),
    actions: app.actionsOf(board).length === 1,
    search: app.searchJobs(board, 'waits for you', e).length === 1,
    column: board.columns.reduce((n, c) => n + c.waiting, 0) === 1,
    list: app.jobsGroups(m).some(g => g.key === 'need' && g.rows.length === 1),
    clear: !app.jobsGroups(m).some(g => g.title === 'Nothing waits for you'),
    bar: /title="Your actions">1</.test(app.navHTML('jobs', m.lists.actions.length)),
    activity: /<dt>Waits for you<\/dt><dd>1</.test(app.activityPage(m)),
    state: /<span class="state you">(Waits for you|Ready to merge)/.test(html),
    steps: bar.why ? null : bar.steps.some(s => s.state === 'wait'),
    now: now ? /The (merge|job) waits for you\./.test(now) : null,
    box: html.includes('<h2>Your action</h2>'),
  };
}
const OWNER = 'factory:needs-owner';
for (const [name, want, o, change] of [
  ['ready to merge', true, { doc: status({ ownerMerge: mergeNow() }) }],
  ['a merge command that is Not known', true, { doc: status({ ownerMerge: mergeNow({ command: 'x' }) }) }],
  ['a merge command, and the pull requests were not read', true, { doc: status({ ownerMerge: mergeNow() }) }, e => { e.pullRequests = null; }],
  ['a merge command for an older commit', false, { doc: status({ ownerMerge: mergeNow({ commit: 'b'.repeat(40) }) }) }],
  ['no merge command', false, { doc: status({ ownerMerge: null }) }],
  ...['to-sort', 'ready', 'building', 'review', 'ci', 'merged', 'stopped'].flatMap(s => [
    ['the label at ' + s, true, { labels: ['factory:' + s, 'round:1', OWNER] }],
    ['the label at ' + s + ', closed', false, { labels: ['factory:' + s, 'round:1', OWNER], open: false }],
    ['no label at ' + s, false, { labels: ['factory:' + s, 'round:1'] }]]),
  ['the label with two states', true, { labels: ['factory:ci', 'factory:review', 'round:1', OWNER] }],
]) {
  test('one answer says if a job waits for you, on each screen: ' + name, () => {
    const got = waitAnswers(o, change);
    eq(Object.entries(got).filter(([, x]) => x !== null && x !== want).map(([k]) => k), [], 'the places that say something else');
    ok(Object.values(got).filter(x => x !== null).length > 9, 'the places that were asked');
  });
}

test('an open job at Merged that waits for you: the step Merge waits', () => {
  eq(steps({ labels: ['factory:merged', OWNER] }), ['Sort done', 'Build done', 'Review done', 'CI done', 'Merge wait'], 'open');
  eq(steps({ labels: ['factory:merged', OWNER], open: false }), ['Sort done', 'Build done', 'Review done', 'CI done', 'Merge done'], 'closed');
});

test('the steps name the present step for a screen reader, and say Not known when no step is known', () => {
  const html = panel({ labels: ['factory:review', 'round:1', 'factory:needs-owner'] });
  eq(count(html, 'aria-current="step"'), 1, 'one present step');
  ok(/<li class="s-wait" aria-current="step"><b>Review<\/b><span>Waits for you/.test(html), 'the step that waits');
  const unknown = panel({ labels: ['factory:ci', 'factory:review', 'round:1'] });
  eq(count(unknown, 'aria-current="step"'), 0, 'no present step');
  ok(text(unknown).includes('The step is Not known.'), 'it says so');
});

/* ---- the simple view and the details ---- */

test('Show details adds its parts below the simple view, and changes nothing above them', () => {
  const o = { labels: ['factory:building', 'round:1', 'factory:needs-owner'], events: running('builder'), doc: status({ state: 'building', needsOwner: true, reason: 'Waits.' }) };
  const html = panel(o), first = simple(o);
  const at = ['class="steps"', '<h2>Your action</h2>', '<h2>The worker now</h2>', '<h2>What happened</h2>', '<h2>Details</h2>', '<h2>On GitHub</h2>'].map(x => html.indexOf(x));
  ok(at.every(x => x >= 0), 'every part is there: ' + at);
  eq(at, at.slice().sort((a, b) => a - b), 'in this order');
  const parts = h => [...h.matchAll(/<h2>(.*?)<\/h2>/g)].map(x => x[1]);
  eq(parts(first), ['Your action', 'The worker now', 'What happened'], 'the simple view has these parts only');
  eq(parts(html), parts(first).concat('Details', 'On GitHub'), 'and the details add two parts below them');
  eq(html.split('<h2>Details</h2>')[0].replace('aria-expanded="true">Hide details', 'aria-expanded="false">Show details').replace(/<section[^>]*>$/, ''), first.slice(0, first.lastIndexOf('</section>') + 10), 'all that is above them stays the same');
  ok(first.includes('aria-expanded="false">Show details<') && html.includes('aria-expanded="true">Hide details<'), 'the button, and its way back');
});

test('what happened: one short line with its own button, and the same list with and without the details', () => {
  const e = entryOf({}), key = app.eventKey(app.historyOf(app.jobView(e.jobs[0], e.pullRequests, e.repository), e, NOW).find(x => x.title.startsWith('The reviewer says FIX FIRST')));
  const closed = simple({}), open = pageOf(e, { details: false, event: [key] }), finding = JOB.events[6].findings[0].text;
  ok(!text(closed).includes(finding), 'the short line has no finding');
  ok(/<button type="button" class="ev"[^>]*aria-expanded="false">(?:(?!<\/button>).)*FIX FIRST(?:(?!<\/button>).)*class="ic turn"/.test(closed), 'the line is a button with a caret: ' + closed);
  ok(!/Read the findings/.test(closed), 'and no second link says it');
  ok(text(open).includes(finding), 'the open line has it');
  eq(count(open, 'aria-expanded="true"'), 1, 'one line is open');
  const list = html => /<h2>What happened<\/h2>.*?<\/section>/.exec(html)[0];
  eq(list(panel({})), list(closed), 'the details open no line');
  eq(list(pageOf(e, { event: [key] })), list(open), 'and close none');
  ok(/<li class="e-ok"><div class="ev">(?:(?!<\/li>).)*The decider sorted the job/.test(closed), 'a line with nothing more is no button');
});

/* ---- the worker now ---- */

const running = (kind, more) => copy(JOB.events).slice(0, kind === 'builder' ? 3 : 6).map(e => (e.kind === 'started' && e.worker === kind ? Object.assign(e, { state: 'running' }, more) : e));
const nowPart = html => text((/<section class="part worker">.*?<\/section>/.exec(html) || [''])[0]);

test('a running builder: who, since when in the time of the PC, its session, and what comes next', () => {
  const html = panel({ labels: ['factory:building', 'round:1'], events: running('builder', { session: LINK }) });
  const words = nowPart(html);
  ok(words.includes('The builder works since 3:59 PM. Claude cloud builder, round 1 of 3. Open the cloud session'), words);
  ok(words.includes('When the builder ends, the reviewer checks the change. Nothing waits for you.'), 'what comes next: ' + words);
  ok(html.includes('<a href="' + LINK + '" target="_blank" rel="noopener">Open the cloud session</a>'), 'the link');
});

test('a running reviewer in round 3: a finding makes the job wait for the owner', () => {
  const labels = r => ['factory:review', 'round:' + r];
  ok(nowPart(panel({ labels: labels(3), events: running('reviewer') })).includes('If not, the job waits for you.'), 'round 3');
  ok(nowPart(panel({ labels: labels(2), events: running('reviewer') })).includes('If not, the builder gets the findings.'), 'round 2');
});

for (const [name, o, want, not] of [
  ['past its time limit', { labels: ['factory:building', 'round:1'], events: running('builder', { state: 'past-limit' }) }, 'The builder started at 3:59 PM. Its time limit is over.', 'works since'],
  ['with a state that is not known', { labels: ['factory:building', 'round:1'], events: running('builder', { state: 'not-known' }) }, 'Its state is Not known.', 'works since'],
  ['with records that are not known', { labels: ['factory:building', 'round:1'], events: null }, 'Not known The app does not know if a worker runs.', 'No worker runs now'],
  ['none', { doc: status({ ownerMerge: null }) }, 'No worker runs now. The job waits for its CI result. Nothing waits for you.', 'works since'],
  ['one that runs, and the job waits for the owner', { labels: ['factory:building', 'round:1', 'factory:needs-owner'], events: running('builder') }, 'The builder works since 3:59 PM. Claude cloud builder, round 1 of 3. The job waits for you.', 'Nothing waits'],
  ['records that are not known, and the merge waits for the owner', { events: null, doc: status({ ownerMerge: mergeNow() }) }, 'The app does not know if a worker runs. The merge waits for you.', 'Nothing waits'],
  ['records that are not known, and the merge command is Not known', { events: null, doc: status({ ownerMerge: mergeNow({ command: 'x' }) }) }, 'The job waits for you.', 'The merge waits'],
  ['none, after a new commit', { doc: status({ ownerMerge: mergeNow({ commit: 'b'.repeat(40) }) }) }, 'The job waits for its CI result. Nothing waits for you.', 'The merge waits'],
  ['none, after the merge', { merged: '2026-12-30T21:12:00Z', doc: status({ ownerMerge: mergeNow() }) }, 'The pull request merged. The coordinator does the next step when it runs. Nothing waits for you.', 'CI result'],
]) {
  test('the worker now, ' + name, () => {
    const words = nowPart(panel(o));
    ok(words.includes(want), words);
    ok(!words.includes(not), 'not "' + not + '": ' + words);
  });
}

test('no worker runs and the job waits for the owner: Your action says it, and no part says it again', () => {
  for (const o of [{ labels: ['factory:ci', 'round:2', 'factory:needs-owner'] }, { doc: status({ ownerMerge: mergeNow() }) }, { doc: status({ ownerMerge: mergeNow({ command: 'x' }) }) }]) {
    for (const html of [simple(o), panel(o)]) { ok(html.includes('<h2>Your action</h2>') && !html.includes('The worker now'), JSON.stringify(o)); }
  }
});

test('a job that stopped has its reason in both views, and Not known when nothing gives one', () => {
  const part = (o, change) => { const e = entryOf(o); if (change) { change(e.jobs[0].status); } return [false, true].map(details => text((/<h2>Why the job stopped<\/h2>(.*?)<\/section>/.exec(pageOf(e, { details })) || [''])[1] || '')); };
  const stopped = { labels: ['factory:stopped', 'round:3'] }, says = reason => Object.assign({ doc: status({ state: 'stopped', round: 3, reason }) }, stopped);
  eq(part(says('The owner stopped the job.')), ['The owner stopped the job.', 'The owner stopped the job.'], 'the reason of the status comment');
  ok(part(stopped)[0].startsWith('Not known.'), 'no status comment: ' + part(stopped)[0]);
  ok(part(stopped, s => { Object.assign(s, { result: 'not-known', reason: 'The status block is not valid JSON.' }); })[1].includes('The status block is not valid JSON.'), 'a comment that the app cannot read');
  eq(part({ doc: status({}) }), ['', ''], 'a job that did not stop has no such part');
  ok(!text(panel({ doc: status({ reason: 'All checks run.' }) })).includes('All checks run.'), 'and a job with no problem shows no reason');
});

test('a merged, a stopped and a closed job have no worker now', () => {
  for (const o of [{ labels: ['factory:merged'] }, { labels: ['factory:stopped'] }, { open: false }]) { ok(!panel(o).includes('The worker now'), JSON.stringify(o)); }
});

/* ---- what happened ---- */

const CI = [{ status: 'completed', conclusion: 'success', commit: HEAD, link: 'https://github.com/contoso/target/actions/runs/1/job/2', completedAt: '2026-12-30T21:13:40Z' }];

test('the real job, newest first: every question of the owner has its line', () => {
  const list = rows({ labels: ['factory:merged'], merged: '2026-12-30T21:16:02Z', ci: CI });
  eq(list.map(x => x.title), [
    'Merged into main', 'CI result passed', 'The reviewer says SHIP: 2 findings, Low', 'The builder finished round 2, tests passed', 'An extra cloud session opened',
    'The reviewer says FIX FIRST: 2 findings', 'The builder finished round 1, tests passed', 'The decider sorted the job: simple, one job'], 'the short lines');
  eq([list[0].linkText, list[1].lines[0], list[2].lines[3]], ['Open pull request 12', 'The run was on commit 73e8a08.', 'The review was on commit 73e8a08.'], 'the pull request and the commits, in the opened lines');
  eq(list.map(x => x.ran), [null, null, '2 minutes', '4 minutes', null, '2 minutes', '3 minutes', null], 'how long each worker ran');
  eq([list[2].lines[0], list[2].lines.filter(Array.isArray).map(l => l[0])], ['Nothing must change.', ['Low', 'Low']], 'the findings of a SHIP');
  eq(list[5].lines.filter(Array.isArray).map(l => l[0]), ['Medium', 'Low'], 'each finding with its impact');
  ok(list[3].lines[0].includes('117 Pester tests'), 'the tests line');
  eq(list[4].lines, ['The job does not need it. It stops by itself.'], 'the extra session');
  eq(list.filter(x => x.kind === 'warn').length, 1, 'one line in the warn colour');
  const html = panel({ labels: ['factory:merged'], merged: '2026-12-30T21:16:02Z', ci: CI });
  ok(html.includes('<time datetime="2026-12-30T21:12:19Z">4:12 PM</time>'), 'the time of the PC');
  ok(!html.includes('Open the cloud session'), 'a job from before the session line has no session link');
});

test('a CI result shows only its end, with GitHub\'s own word for a result that is no pass and no fail', () => {
  const one = r => rows({ ci: [Object.assign({}, CI[0], r)] }).filter(x => x.title.startsWith('CI result')).map(x => [x.kind, x.title, x.lines[0]]);
  eq(one({ conclusion: 'failure' }), [['bad', 'CI result failed', 'The run was on commit 73e8a08.']], 'failure');
  eq(one({ conclusion: 'cancelled' }), [['unk', 'CI result ended: Cancelled', 'The run was on commit 73e8a08.']], 'cancelled');
  eq(one({ status: 'in_progress', conclusion: null, completedAt: null }), [], 'a run that did not end');
  eq(one({ completedAt: null }), [], 'an end with no time');
});

test('records that are not known are not an empty list, and an empty list is not Not known', () => {
  const unknown = panel({ events: null });
  ok(text(unknown).includes('The records of this job: Not known'), 'not known');
  ok(!unknown.includes('has no record yet'), 'no word of an empty list');
  const old = entryOf({}); delete old.jobs[0].events;
  eq(app.jobView(old.jobs[0], []).events, null, 'a snapshot of version 2');
  const none = panel({ events: [] });
  ok(none.includes('The job ticket has no record yet.'), 'empty');
  ok(!none.includes('The records of this job: Not known'), 'and known');
});

// want: the kind, the line, and what is below it: a sentence, or [impact, text].
for (const [name, change, want] of [
  ['a security pass with no finding', { kind: 'verdict', worker: 'security-reviewer', verdict: 'CLEAN', commit: HEAD, findings: [] }, ['ok', 'The security reviewer says CLEAN: no findings', ['The review was on commit 73e8a08.']]],
  ['a SHIP with a finding that is not Low', { kind: 'verdict', worker: 'reviewer', verdict: 'SHIP', findings: [{ impact: 'Medium', text: 'A.' }] }, ['ok', 'The reviewer says SHIP: 1 finding', ['Nothing must change.', ['Medium', 'A.']]]],
  ['a SHIP whose findings nobody can count', { kind: 'verdict', worker: 'reviewer', verdict: 'SHIP', findings: null }, ['ok', 'The reviewer says SHIP', ['The count of findings is Not known.']]],
  ['findings that nobody can count', { kind: 'verdict', worker: 'reviewer', verdict: 'FIX FIRST', findings: null }, ['warn', 'The reviewer says FIX FIRST', ['The count of findings is Not known.']]],
  ['a report that says what must change', { kind: 'verdict', worker: 'reviewer', verdict: 'FIX FIRST', commit: HEAD, findings: [{ impact: 'High', text: 'A.', part: 'must-fix' }, { impact: 'Low', text: 'B.', part: 'note' }, { impact: 'Low', text: 'C.', part: 'already-there' }] },
    ['warn', 'The reviewer says FIX FIRST: 1 finding', [['High', 'A.'], 'The report also has 2 findings, Low. They need no change.', ['Low', 'B.'], ['Low', 'C.'], 'The review was on commit 73e8a08.']]],
  ['a report that says it for some items only', { kind: 'verdict', worker: 'reviewer', verdict: 'FIX FIRST', findings: [{ impact: 'High', text: 'A.', part: 'must-fix' }, { impact: 'Low', text: 'B.', part: null }] },
    ['warn', 'The reviewer says FIX FIRST: 2 findings', [['High', 'A.'], ['Low', 'B.']]]],
  ['a FIX FIRST with no item that must change', { kind: 'verdict', worker: 'reviewer', verdict: 'FIX FIRST', findings: [{ impact: 'Low', text: 'B.', part: 'note' }] },
    ['warn', 'The reviewer says FIX FIRST', ['The count of findings is Not known.', 'The report also has 1 finding, Low. It needs no change.', ['Low', 'B.']]]],
  // In the warn colour (SF-APP-DESIGN-A-1): the simple view shows one line, and
  // the owner must see that this report does not agree with its verdict.
  ['a SHIP whose report says that something must change', { kind: 'verdict', worker: 'reviewer', verdict: 'SHIP', findings: [{ impact: 'High', text: 'A.', part: 'must-fix' }] },
    ['warn', 'The reviewer says SHIP: 1 finding', ['The report also says that something must change.', ['High', 'A.']]]],
  ['a verdict word that the app does not know', { kind: 'verdict', worker: 'reviewer', verdict: 'MAYBE', findings: [] }, ['unk', 'The reviewer gave a verdict that the app does not know', []]],
  ['a builder that failed', { kind: 'ended', worker: 'builder', round: 2, result: 'failed', startedAt: '2026-12-30T19:00:00Z' }, ['bad', 'The builder failed in round 2', []]],
  ['a builder that finished, with tests that failed', { kind: 'ended', worker: 'builder', round: 1, result: 'finished', tests: 'failed. 2 of 90.' }, ['ok', 'The builder finished round 1, tests failed', ['Tests: failed. 2 of 90.']]],
  ['a builder whose words on the tests are no pass and no fail', { kind: 'ended', worker: 'builder', round: 1, result: 'finished', tests: 'not run' }, ['ok', 'The builder finished round 1', ['Tests: not run']]],
  ['an end with a result that nobody knows', { kind: 'ended', worker: 'builder', round: 1, result: 'other' }, ['unk', 'The builder ended. The result is Not known', []]],
  ['an end with no start', { kind: 'ended', worker: 'builder', round: 2, result: 'finished' }, ['ok', 'The builder finished round 2', []]],
  ['a record that changed', { kind: 'unreadable', worker: 'reviewer' }, ['unk', 'A record of the reviewer is Not known', ['It changed after its first write, or the factory cannot read it.']]],
  ['a feature that is risky', { kind: 'sorted', worker: 'decider', facts: { intake: 'eligible', scope: 'feature', complexity: 'complex', risk: 'risky' } }, ['ok', 'The decider sorted the job: complex, a feature that needs a design, risky', []]],
  ['a decider that is not sure', { kind: 'sorted', worker: 'decider', facts: { intake: 'eligible', scope: 'one-job', complexity: 'not-sure', risk: 'normal' } }, ['warn', 'The decider sorted the job: not sure if simple or complex, one job', []]],
]) {
  test('one event: ' + name, () => {
    const e = Object.assign({ at: '2026-12-30T21:12:19Z', round: null, workType: null }, change);
    const w = app.eventWords(e, entryOf({}));
    eq([w.kind, w.title, w.lines], want, 'the words');
  });
}

test('a worker that failed shows how long it ran', () => {
  const w = app.eventWords({ kind: 'ended', worker: 'builder', round: 2, result: 'failed', startedAt: '2026-12-30T19:00:00Z', at: '2026-12-30T21:12:19Z' }, entryOf({}));
  eq(w.ran, '2 hours 12 minutes', 'how long');
});

test('a finding has its impact in one column and its text beside it, both escaped', () => {
  const x = { lines: ['Nothing must change.', ['Low', '<b>A</b>']], link: null, session: null };
  eq(app.moreHTML(x, false), '<p>Nothing must change.</p><dl class="find-row"><dt>Low</dt><dd>&lt;b&gt;A&lt;/b&gt;</dd></dl>', 'the row');
  eq(app.moreHTML({ lines: [], link: null, session: null }, false), '', 'nothing more');
  const e = entryOf({}), v = viewOf({})[0], html = pageOf(e, { event: app.historyOf(v, e, NOW).map(app.eventKey) });
  eq(count(html, '<dl class="find-row">'), JOB.events.reduce((n, x2) => n + (x2.findings || []).length, 0), 'each finding of the job has its own row');
});

/* ---- the model of each worker (SF-MODEL-NEWEST-1) ---- */

const NEW = 'claude-opus-5-6', OLD = 'claude-opus-5-5';
const usedBy = (issue, at, model, more) => ({ issue, title: 'x', open: false, labels: ['factory:merged'], events: [Object.assign({ kind: 'started', worker: 'builder', round: 1, workType: 'claude-cloud-builder', at, model }, more)] });
const withModel = (worker, model) => copy(JOB.events).map(e => (e.worker === worker ? Object.assign(e, { model }) : e));
function modelText(o, earlier) {
  const e = entryOf(o);
  e.jobs = e.jobs.concat(earlier || []);
  const html = pageOf(e).split('<h2>Details</h2>')[1].split('</section>')[0];
  return text(/<dt>Model asked for<\/dt>.*?<dt>Round<\/dt>/.exec(html)[0] + ' ' + (/<\/dl>(.*)/.exec(html) || ['', ''])[1]).replace(' Round', '');
}

test('the details say the model asked for and the model used, for the newest worker of each kind', () => {
  const words = modelText({ events: withModel('builder', NEW) });
  // SF-APP-DESIGN-A-1: one answer when the workers have the same, else each one.
  eq(words, 'Model asked for Newest Claude Opus Model used Builder: ' + NEW + ' Reviewer: Not known', 'a reviewer whose claim names no model');
  eq(modelText({ events: copy(JOB.events).map(e => (e.kind === 'started' ? Object.assign(e, { model: NEW }) : e)) }), 'Model asked for Newest Claude Opus Model used ' + NEW, 'the same model is there once');
  const rounds = copy(JOB.events).map(e => (e.kind === 'started' && e.worker === 'builder' ? Object.assign(e, { model: e.round === 1 ? OLD : NEW }) : e));
  ok(modelText({ events: rounds }).includes('Model used Builder: ' + NEW), 'the newest worker, not the first one');
});

test('the model asked for is the one of the work type of that worker, not of the job', () => {
  const events = withModel('builder', NEW).map(e => (e.worker === 'builder' ? Object.assign(e, { workType: 'claude-code-pc-builder' }) : e));
  const words = modelText({ events });
  ok(words.startsWith('Model asked for Builder: Claude Opus 5.6 Reviewer: Newest Claude Opus Model used'), words);
});

test('a job with no worker yet names the model asked for, and used is Not known', () => {
  ok(modelText({ events: [] }).startsWith('Model asked for Newest Claude Opus Model used Not known'), 'no event');
  ok(modelText({ events: null }).startsWith('Model asked for Newest Claude Opus Model used Not known'), 'events that are not known');
  ok(modelText({ events: [], labels: ['factory:to-sort'] }).startsWith('Model asked for Not known Model used Not known'), 'no work type');
});

test('a model in another form is Not known, and never on the page', () => {
  for (const bad of ['Claude Opus 5.6', '<img src=x>', 'claude-' + 'a'.repeat(58), 7, 'constructor', NEW + '\n']) {
    const words = modelText({ events: withModel('builder', bad) });
    eq(words, 'Model asked for Newest Claude Opus Model used Not known', String(bad));
    ok(!rows({ events: withModel('builder', bad) }).some(x => x.lines.some(l => String(l).startsWith('Model used'))), 'no line for ' + bad);
  }
});

test('the page and the module take the same form of a model id', () => {
  const ids = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/claude-model-ids.json'), 'utf8'));
  ok(ids.taken.length > 3 && ids.refused.length > 15, 'the fixture is read');
  for (const id of ids.taken) { eq(app.usedModelOf({ model: id }), id, id); }
  for (const id of ids.refused) { eq(app.usedModelOf({ model: id }), null, String(id)); }
  eq(app.usedModelOf(null), null, 'no worker');
});

const AT = '2026-12-30T10:00:00Z', EARLIER = '2026-12-30T09:00:00Z', LATER = '2026-12-30T23:00:00Z';
for (const [name, earlier, want] of [
  ['another model', [usedBy(9, AT, OLD)], 'The model of the builder changed. Job 9 used ' + OLD + '.'],
  ['the same model', [usedBy(9, AT, NEW)], null],
  ['no other job', [], null],
  ['a job whose model is not known', [usedBy(9, AT, null)], null],
  ['the newest of two jobs has the same model', [usedBy(8, EARLIER, OLD), usedBy(9, AT, NEW)], null],
  ['the newest of two jobs has another model, in any order of the list', [usedBy(9, AT, OLD), usedBy(8, EARLIER, NEW)], 'Job 9 used ' + OLD + '.'],
  ['a newer job with no known model does not hide an older one', [usedBy(8, EARLIER, OLD), usedBy(9, AT, null)], 'Job 8 used ' + OLD + '.'],
  ['a job that started later', [usedBy(12, LATER, OLD)], null],
  ['another work type', [usedBy(9, AT, OLD, { workType: 'claude-cloud-reviewer' })], null],
  ['a model in another form', [usedBy(9, AT, 'Claude Opus 5.5')], null],
  ['a job whose events are not known', [Object.assign(usedBy(9, AT, OLD), { events: null })], null],
]) {
  test('one line says that the model changed: ' + name, () => {
    const words = modelText({ events: withModel('builder', NEW) }, earlier);
    if (want) { ok(words.includes(want), words); eq(count(words, 'changed.'), 1, 'one line'); } else { ok(!words.includes('changed'), words); }
  });
}

test('no line says that the model changed when the model of this job is not known, or in the same job', () => {
  ok(!modelText({ events: withModel('builder', null) }, [usedBy(9, AT, OLD)]).includes('changed'), 'not known');
  const rounds = copy(JOB.events).map(e => (e.kind === 'started' && e.worker === 'builder' ? Object.assign(e, { model: e.round === 1 ? OLD : NEW }) : e));
  ok(!modelText({ events: rounds }).includes('changed'), 'two rounds of one job');
});

test('the row of a worker names the model that it used, when it is known', () => {
  const list = rows({ events: withModel('reviewer', NEW) });
  eq(list.filter(x => x.lines.includes('Model used: ' + NEW + '.')).map(x => x.title.split(' ').slice(0, 2).join(' ')), ['The reviewer', 'The reviewer'], 'both reviews');
  ok(!list.some(x => x.lines.some(l => l.includes('Model used: Not known'))), 'no line for a model that is not known');
  const built = rows({ events: withModel('builder', NEW) }).filter(x => x.lines.includes('Model used: ' + NEW + '.')).map(x => x.title);
  eq(built.filter(t => t.startsWith('The builder finished')).length, 2, 'both builds: ' + built);
  const runs = rows({ labels: ['factory:building', 'round:1'], events: running('builder', { model: NEW }) });
  ok(runs.some(x => x.title === 'The builder started round 1' && x.lines.includes('Model used: ' + NEW + '.')), 'a builder that runs');
});

/* ---- one row for each worker ---- */

const titles = events => rows({ events, own: { result: 'none', number: null } }).map(x => [x.title + '.'].concat(x.ran ? 'It ran ' + x.ran + '.' : [], x.lines).join(' '));

test('a worker with no end has one row: when it started, and if a session took the work', () => {
  const start = JOB.events[1], claim = JOB.events[2];
  const run = Object.assign({}, start, { state: 'running', workType: 'claude-cloud-builder' });
  const type = app.workTypeName(entryOf({}), 'claude-cloud-builder') + '.';
  eq(titles([run, claim]), ['The builder started round 1. ' + type + ' A session took the work at 3:59 PM.'], 'with a claim');
  eq(titles([run]), ['The builder started round 1. ' + type + ' No session took the work yet.'], 'with no claim');
  const on = key => titles([Object.assign({}, run, { workType: key })])[0];
  ok(on('claude-code-pc-builder').endsWith('No session took the work yet.'), 'the command on the PC writes a claim too: ' + on('claude-code-pc-builder'));
  for (const key of ['copilot-coding-agent', 'copilot-cli-reviewer', 'not-in-the-registry']) { ok(!/session/.test(on(key)), 'no claim is no answer for ' + key + ': ' + on(key)); }
  ok(!/session/.test(titles([Object.assign({}, run, { state: 'past-limit' })])[0]), 'only a worker that runs can wait for its session');
});

test('a second worker of the same round keeps its own row, and never takes the end of the first one', () => {
  const [start, claim, end] = JOB.events.slice(1, 4);
  const failed = Object.assign({}, end, { result: 'failed', tests: null });
  const again = Object.assign({}, start, { at: '2026-12-30T21:10:00Z', state: 'running' });
  const claim2 = Object.assign({}, claim, { at: '2026-12-30T21:10:30Z', startedAt: again.at });
  const list = titles([start, claim, failed, again, claim2]);
  eq(list.length, 2, JSON.stringify(list));
  ok(list[0].startsWith('The builder started round 1.') && list[0].endsWith('A session took the work at 4:10 PM.'), list[0]);
  ok(list[1].startsWith('The builder failed in round 1. It ran 3 minutes.'), list[1]);
});

test('a reviewer with a verdict and an end record has one row, except when the end says failed', () => {
  const verdict = JOB.events[6], start = JOB.events[4];
  const end = Object.assign({}, JOB.events[3], { worker: 'reviewer', at: '2026-12-30T21:07:00Z', startedAt: start.at });
  eq(titles([start, verdict, end]).length, 1, 'finished');
  eq(titles([start, verdict, Object.assign({}, end, { result: 'failed' })]).length, 2, 'failed');
  eq(titles([start, verdict, Object.assign({}, end, { worker: 'security-reviewer' })]).length, 2, 'the end of another worker');
  const loose = Object.assign({}, end, { startedAt: null });
  eq(titles([Object.assign({}, verdict, { startedAt: null }), loose]).length, 2, 'two ends with no start are not one worker');
});

test('the one row of a worker that ended has its session', () => {
  const events = copy(JOB.events).slice(1, 4).map(e => Object.assign(e, { session: LINK }));
  eq(rows({ events, own: { result: 'none', number: null } }).map(x => x.session), [LINK], 'on the end row');
});

test('a claim whose start nobody knows keeps its row', () => {
  eq(titles([Object.assign({}, JOB.events[2], { startedAt: null })]), ['A session took the work of the builder.'], 'the claim');
});

/* ---- the pull request of the job ---- */

const STRANGER = { number: 99, title: 'x', link: 'https://github.com/contoso/target/pull/99', state: 'merged', draft: false, headCommit: HEAD, closesIssues: [11], mergedAt: '2026-12-30T21:18:00Z',
  ciResultRuns: [{ status: 'completed', conclusion: 'success', commit: HEAD, link: 'https://github.com/contoso/target/actions/runs/9/job/9', completedAt: '2026-12-30T21:17:00Z' }] };

test('the pull request of a stranger puts nothing in the history, in a table or in a merge time', () => {
  for (const own of [{ result: 'one', number: 12 }, { result: 'none', number: null }, { result: 'not-known', number: null }, undefined]) {
    const o = { own, more: [STRANGER], labels: ['factory:merged'] };
    const [v, e] = viewOf(o);
    ok(!rows(o).some(x => /CI result|[Mm]erged/.test(x.title)), 'the history: ' + JSON.stringify(own));
    ok(!v.pulls.some(p => p.number === 99), 'the pull requests of the job');
    eq(app.historyRows(app.boardOf(e))[0].mergedAt, null, 'the merge time');
  }
});

test('On GitHub has the CI workflow run that is not over, else the one that ended last', () => {
  const run = (n, completedAt) => Object.assign({}, CI[0], { link: 'https://github.com/contoso/target/actions/runs/' + n, completedAt });
  const link = ci => (/<a href="([^"]*)"[^>]*>CI workflow run</.exec(panel({ ci }).split('<h2>On GitHub</h2>')[1]) || [null, null])[1];
  eq(link([run(1, '2026-12-30T20:00:00Z'), run(2, '2026-12-30T21:00:00Z'), run(3, '2026-12-30T20:30:00Z')]), run(2).link, 'the newest end');
  eq(link([run(1, '2026-12-30T20:00:00Z'), run(4, null), run(2, '2026-12-30T21:00:00Z')]), run(4).link, 'a run that is not over');
  eq([link([]), link([Object.assign(run(1, null), { link: 'javascript:alert(1)' })])], [null, null], 'no run, and an address that is no link');
  ok(!panel({ ci: [Object.assign(run(1, null), { link: 'javascript:alert(1)' })] }).includes('CI workflow run<'), 'and no words with nothing to open');
});

test('On GitHub names a pull request that is not the factory\'s as such', () => {
  const part = o => text(panel(o).split('<h2>On GitHub</h2>')[1]);
  const words = part({ more: [STRANGER] });
  ok(words.startsWith('Job ticket 11 Pull request 12 Pull request 99'), words);
  ok(words.includes('Pull request 99 This is not the pull request of the factory. Its text says that it closes this job ticket.'), words);
  eq(count(words, 'Pull request 12'), 1, 'the pull request of the job is there once: ' + words);
  const unknown = part({ own: { result: 'not-known', number: null } });
  ok(unknown.includes('Pull request 12 Its text says that it closes this job ticket. The app does not know if the factory made it.'), unknown);
  ok(part({ own: { result: 'none', number: null } }).includes('No pull request comes from the branch of this job.'), 'none');
  // SF-CI-AFTER-REVIEW-1: before CI the job has no pull request, and that is
  // the normal order. The panel says when it opens.
  const early = { 'to-sort': true, ready: true, building: true, review: true, ci: false, merged: false, stopped: false };
  eq(Object.keys(early).sort(), global.STAGE_ORDER.slice().sort(), 'every stage');
  for (const [stage, yet] of Object.entries(early)) {
    const words2 = part({ own: { result: 'none', number: null }, labels: ['factory:' + stage, 'round:1'] });
    eq(words2.includes('No pull request yet. The factory opens one after the review.'), yet, stage + ': ' + words2);
    eq(words2.includes('No pull request comes from the branch of this job.'), !yet, stage + ': ' + words2);
  }
  ok(!part({ labels: ['factory:review', 'round:2'] }).includes('No pull request yet.'), 'a pull request that is open in a later round');
  const [closed, e] = viewOf({ own: { result: 'none', number: null }, labels: ['factory:review', 'round:1'] });
  ok(!app.jobPage(Object.assign(closed, { open: false }), modelOf(app, e, { now: NOW, details: true })).includes('No pull request yet.'), 'a closed job ticket gets none');
});

test('a pull request that is not known is said in the history, and also when its CI result runs are not known', () => {
  const said = o => text(panel(o).split('<h2>What happened</h2>')[1].split('<h2>Item file</h2>')[0]);
  const lost = 'The pull request of this job is Not known. This list shows no CI result and no merge.';
  ok(said({ own: { result: 'not-known', number: null } }).includes(lost), 'not known');
  ok(said({ own: { result: 'one', number: 77 } }).includes(lost), 'the snapshot does not hold it');
  ok(!said({}).includes(lost) && !said({ own: { result: 'none', number: null } }).includes(lost), 'known');
  ok(said({ ci: null }).includes('The CI result runs are Not known. This list shows no CI result.'), 'the runs');
  ok(!said({}).includes('The CI result runs are Not known'), 'the runs are known');
});

test('a search finds a job by any pull request that names it', () => {
  const [v] = viewOf({ more: [STRANGER] });
  for (const q of ['#12', '#99']) { ok(app.matchJob(v, q, entryOf({})), q); }
});

/* ---- does anything wait for the owner? ---- */

for (const [name, o] of [
  ['the status that nobody could read', { labels: ['factory:building', 'round:1'], status: { result: 'not-known', reason: 'x', document: null } }],
  ['labels that nobody could read', { labels: null }],
  ['a status that says that the owner must act, and labels that do not', { labels: ['factory:building', 'round:1'], doc: status({ state: 'building', needsOwner: true }) }],
  ['CI and no status comment', {}],
  ['CI and a status comment from before the field of the merge', { doc: status({}) }],
  ['CI and a status comment of another state', { doc: status({ state: 'review', ownerMerge: null }) }],
]) {
  test('never "Nothing waits for you", with ' + name, () => {
    const e = entryOf(o);
    if (o.status) { Object.assign(e.jobs[0].status, o.status); }
    const html = app.workerNowHTML(app.jobView(e.jobs[0], e.pullRequests), e, false, NOW);
    ok(!html.includes('Nothing waits'), text(html));
    ok(text(html).includes('Not known: the app does not know if this job waits for you.'), text(html));
  });
}

/* What each stage may say with no worker that runs and nothing that waits for
 * the owner: the next step, and if it may say "Nothing waits for you". A
 * stage with no entry here fails the first test. */
const CALM = {
  'to-sort': ['Next, the decider sorts the job.', true], ready: ['Next, the coordinator starts a builder.', true],
  building: ['The coordinator does the next step when it runs.', true], review: ['The coordinator does the next step when it runs.', true],
  ci: ['The job waits for its CI result.', true],
  merged: null, stopped: null, // the job ended: no part "The worker now"
  'not-known': ['Correct the labels on GitHub.', false],
};
const LABELS_NOT_KNOWN = [
  ['two state labels', ['factory:ci', 'factory:review', 'round:1']], ['no state label', ['round:1']],
  ['a state label that nobody knows', ['factory:example', 'round:1']], ['no round label', ['factory:building']],
  ['two round labels', ['factory:building', 'round:1', 'round:2']], ['a round label that nobody knows', ['factory:building', 'round:9']],
  ['two work type labels', ['factory:building', 'round:1', 'worker:a', 'worker:b']], ['labels that nobody could read', null],
];

test('every stage has its own words in The worker now', () => {
  eq(Object.keys(CALM).sort(), global.STAGE_ORDER.concat('not-known').sort(), 'every stage of the step table, and Not known');
  for (const stage of global.STAGE_ORDER) {
    const o = { labels: ['factory:' + stage, 'round:1'], doc: status({ state: stage, round: 1, ownerMerge: null }) };
    eq(viewOf(o)[0].stage, stage, 'the stage');
    const words = nowPart(panel(o));
    if (CALM[stage] === null) { eq(words, '', stage); continue; }
    ok(words.includes(CALM[stage][0]), stage + ': ' + words);
    eq(words.includes('Nothing waits for you.'), CALM[stage][1], stage + ': ' + words);
  }
});

for (const [name, labels] of LABELS_NOT_KNOWN) {
  test('a job whose stage is Not known promises nothing, and says where to look: ' + name, () => {
    for (const [what, more] of [
      ['no status comment', {}], ['a status comment', { doc: status({ state: 'building', ownerMerge: null }) }],
      ['a worker that runs', { events: running('builder') }], ['a worker past its time limit', { events: running('builder', { state: 'past-limit' }) }], ['records that are not known', { events: null }],
    ]) {
      const [v] = viewOf(Object.assign({ labels }, more));
      eq(v.stage, 'not-known', 'the stage');
      const words = nowPart(panel(Object.assign({ labels }, more)));
      ok(text(panel(Object.assign({ labels }, more))).includes('What is wrong The state is Not known. ' + v.stageWhy), what + ': why');
      eq(words.includes(CALM['not-known'][0]), !!labels, what + ': the labels that the owner corrects: ' + words);
      ok(words.includes('the app does not know if this job waits for you.'), what + ': ' + words);
      ok(!/Nothing waits|next step|Next,|When the builder ends/.test(words), what + ': ' + words);
    }
    if (!labels) { return; }
    const words = nowPart(panel({ labels: labels.concat('factory:needs-owner') }));
    ok(words.includes(CALM['not-known'][0]) && words.includes('The job waits for you.'), 'with the owner label: ' + words);
  });
}

test('the text of a worker is escaped and is never a link', () => {
  const bad = '<img src=x onerror=alert(1)> https://example.com/x';
  const events = copy(JOB.events);
  events[3].tests = bad;
  events[6].findings[0].text = bad;
  const e = entryOf({ events }), html = pageOf(e, { event: app.historyOf(app.jobView(e.jobs[0], e.pullRequests, e.repository), e, NOW).map(app.eventKey) });
  ok(!html.includes('<img'), 'no element');
  eq(count(html, '&lt;img src=x onerror=alert(1)&gt;'), 2, 'escaped, two times');
  ok(!html.includes('href="https://example.com'), 'no link');
});

test('only the strict address of a session is a link, whatever the snapshot holds', () => {
  for (const url of ['https://example.com/code/session_Example01ABCDEF', 'https://claude.ai.example.com/code/session_Example01ABCDEF', 'javascript:alert(1)', 'http://claude.ai/code/session_Example01ABCDEF',
    LINK + '?x=1', LINK + '"x', 'https://claude.ai/code/cse_Example01ABCDEF', 'https://claude.ai/settings', null, 7]) {
    eq(app.sessionLinkHTML(url, false), '', String(url));
  }
  ok(app.sessionLinkHTML(LINK, false).includes('href="' + LINK + '"'), 'the strict one');
  ok(!app.sessionLinkHTML(LINK, true).includes('href'), 'no link in the demo');
});

test('a time of another day shows its day', () => {
  eq(app.localTime('2026-12-30T21:12:19Z', NOW), '4:12 PM', 'today');
  eq(app.localTime('2026-12-29T21:12:19Z', NOW), 'Dec 29, 4:12 PM', 'yesterday');
  eq(app.localTime('2025-12-29T21:12:19Z', NOW), 'Dec 29, 2025, 4:12 PM', 'last year');
  eq(app.localTime('nonsense', NOW), 'Not known', 'no time');
});

/* ---- the page reads again by itself ---- */

test('the wait comes from the count of requests, and is longer with no open job or after a failed read', () => {
  const wait = (o, fails) => app.refreshWait(entryOf(o), fails || 0) / 1000;
  eq(wait({ requests: 5 }), 30, 'never less than 30 seconds');
  eq(wait({ requests: 40 }), 57.6, '40 requests');
  ok(40 * 3600 / wait({ requests: 40 }) <= 2500, 'at most half of the limit of GitHub');
  eq(wait({ requests: null }), 300, 'a count that is not known');
  eq(wait({ requests: 5, labels: ['factory:merged'] }), 300, 'no open job');
  eq(wait({ requests: 100, labels: ['factory:merged'] }), 576, 'no open job and many requests');
  eq(wait({ requests: 5, open: false }), 300, 'a closed issue is no open job');
  eq([1, 2, 3].map(n => wait({ requests: 5 }, n)), [60, 120, 240], 'twice as long after each failed read');
  eq(wait({ requests: 5 }, 50), 900, 'at most 15 minutes');
  eq(wait({ requests: 1000 }, 50), 1440, 'and never less than the count asks');
  eq([1, 2, 3, 50].map(n => app.refreshWait(null, n) / 1000), [60, 120, 240, 900], 'after a first read that failed');
});

/* The page on Start-SfApp with one view. reads holds one entry for each read
 * that the page sent; answer() ends it. */
function openPage() {
  const els = {}, ages = [];
  const page = { els, reads: [], ages, now: NOW };
  Date.now = () => page.now;
  global.document = {
    getElementById: id => (els[id] || (els[id] = { id, innerHTML: '', value: '', className: '', focus() { page.focused = id; } })),
    querySelector: () => null, contains: () => false, activeElement: null, title: '', visibilityState: 'visible',
  };
  global.window = { matchMedia: () => ({ matches: true }), location: { hash: '' }, history: { replaceState() { } } };
  global.setTimeout = () => 0;
  global.clearTimeout = () => { };
  global.openServerSource = () => new Promise((resolve, reject) => {
    page.reads.push({
      answer: entry => resolve({ kind: 'server', listRepositories: async () => ({ result: 'ok', reason: null, repositories: ['contoso/target'] }), readRepository: async () => ({ result: 'ok', reason: null, repository: entry }) }),
      fail: reason => resolve({ kind: 'server', listRepositories: async () => ({ result: 'not-known', reason, repositories: [] }), readRepository: async () => ({ result: 'not-known', reason, repository: null }) }),
      stop: () => reject(new Error('planted')),
    });
  });
  global.ui = liftConst(PAGE, 'ui');
  Object.assign(global.ui, { served: true, session: { ok: true, token: 'a1'.repeat(32) }, source: { kind: 'server' }, list: { result: 'ok', reason: null, repositories: ['contoso/target'] },
    repository: 'contoso/target', entry: entryOf({ labels: ['factory:building', 'round:1'], events: running('builder') }) });
  global.ui.fresh.dueAt = NOW;
  app.go('jobs', '11');
  return page;
}
const settle = async () => { for (let i = 0; i < 20; i++) { await Promise.resolve(); } };
const barWords = page => text(page.els.bands.innerHTML + ' ' + page.els.foot.innerHTML);
const jobWords = page => text(page.els.detail.innerHTML);

test('the job moves, and the open job view shows it with no reload', async () => {
  const page = openPage();
  ok(jobWords(page).includes('The builder works since'), 'before');
  app.refreshTick();
  eq(page.reads.length, 1, 'one read');
  page.now += 4000;
  page.reads[0].answer(entryOf({ ci: CI, readAt: '2026-12-30T21:20:01Z' }));
  await settle();
  ok(jobWords(page).includes('CI result passed'), 'after');
  ok(!jobWords(page).includes('The builder works since'), 'the old view is gone');
  ok(barWords(page).includes('Last read 3 seconds ago'), barWords(page));
  eq(global.ui.fresh.dueAt, page.now + 57600, 'the next read');
  eq([global.ui.place, global.ui.sel.jobs], ['jobs', '11'], 'the job stays open');
});

test('no read starts before its time, beside another read, in a page that nobody sees, or beside a choice', async () => {
  const page = openPage();
  const none = what => { app.refreshTick(); eq(page.reads.length, 0, what); };
  page.now -= 1; none('before its time'); page.now += 1;
  document.visibilityState = 'hidden'; none('hidden'); document.visibilityState = 'visible';
  global.ui.writes = [{ sentAt: page.now }]; none('an owner action runs'); global.ui.writes = [];
  for (const id of ['pause', 'picker']) { global.ui.open.push(id); none(id); global.ui.open.pop(); }
  global.ui.source = { kind: 'snapshot' }; none('a snapshot file'); global.ui.source = { kind: 'server' };
  global.ui.demo = true; none('the demo'); global.ui.demo = false;
  global.ui.repository = null; none('no repository'); global.ui.repository = 'contoso/target';
  global.ui.reading = true; none('the first read'); global.ui.reading = false;
  app.refreshTick(); page.now += 1e6;
  eq(app.refreshTick(), null, 'a tick beside a read starts nothing');
  eq(page.reads.length, 1, 'one read at a time');
  app.readServer();
  eq(page.reads.length, 1, 'the picker gets the read that runs');
  page.reads[0].fail('x'); await settle();
  app.readServer();
  eq(page.reads.length, 2, 'a new read after it ended');
});

test('a failed read keeps the last good view, with its age, and says so on each page', async () => {
  const page = openPage();
  app.refreshTick();
  page.now += 60000;
  page.reads[0].fail('GitHub did not answer.');
  await settle();
  ok(jobWords(page).includes('The builder works since'), 'the last good view');
  for (const place of ['jobs', 'settings']) {
    app.go(place);
    // A band under the top bar: a phone shows it also while a job is open.
    ok(text(page.els.bands.innerHTML).includes('The newest read failed. GitHub did not answer. This is the view before it. Last read 65 seconds ago .'), place + ': ' + barWords(page));
  }
  eq(global.ui.fresh.dueAt, page.now + 115200, 'twice the wait');
  page.now += 115200; app.refreshTick();
  page.reads[1].answer(entryOf({ readAt: new Date(page.now).toISOString() })); await settle();
  ok(!barWords(page).includes('The newest read failed.'), 'a good read takes the message away');
  eq(global.ui.fresh.dueAt, page.now + 57600, 'the wait is short again');
});

test('a read that stops with an error does not stop the next one', async () => {
  const page = openPage();
  app.refreshTick(); page.reads[0].stop(); await settle();
  ok(barWords(page).includes('The newest read failed.'), 'it says so');
  page.now += 1e6; app.refreshTick();
  eq(page.reads.length, 2, 'the next read');
});

for (const [name, less] of [
  ['the records of a job', e => { e.jobs[0].events = null; }],
  ['one read', e => { e.reads.pullRequests = { result: 'not-known', reason: 'x' }; e.pullRequests = null; }],
]) {
  test('an answer that lost ' + name + ' does not replace the view, until the third one', async () => {
    const page = openPage();
    for (let i = 0; i < 3; i++) {
      const e = entryOf({ readAt: new Date(page.now).toISOString() }); less(e);
      app.refreshTick(); page.reads[i].answer(e); await settle();
      eq(global.ui.entry === e, i === 2, 'answer ' + (i + 1));
      eq(barWords(page).includes('The newest read failed.'), i < 2, 'the message ' + (i + 1));
      page.now += 1e6;
    }
  });
}

/* The page of Start-SfApp when its first read failed: no list, no view. */
async function openFailed(session) {
  const page = openPage();
  Object.assign(global.ui, { repository: null, entry: null, open: [] });
  global.ui.session = session || global.ui.session;
  await app.showRepository({ kind: 'server' }, { result: 'not-known', reason: 'GitHub did not answer.', repositories: [] }, null);
  return page;
}

test('after a first read that failed, the page reads again by itself, says so, and then shows the job', async () => {
  const page = await openFailed();
  eq(global.ui.fresh.dueAt, page.now + 60000, 'soon');
  ok(barWords(page).includes('Last read: Not known. The page reads again by itself.'), barWords(page));
  app.refreshTick(); eq(page.reads.length, 0, 'not before its time');
  page.now += 60000; app.refreshTick();
  eq(page.reads.length, 1, 'the second read');
  page.reads[0].fail('GitHub is slow.'); await settle();
  eq(global.ui.fresh.dueAt, page.now + 120000, 'later');
  ok(jobWords(page).includes('GitHub is slow.'), 'the newest reason');
  page.now += 120000; app.refreshTick();
  page.reads[1].answer(entryOf({ readAt: new Date(page.now).toISOString() })); await settle();
  eq(global.ui.repository, 'contoso/target', 'the repository that Start-SfApp serves');
  ok(text(page.els.tools.innerHTML).includes('contoso/target') && !barWords(page).includes('Last read: Not known'), barWords(page));
  eq(global.ui.fresh.fails, 0, 'a good read');
});

test('a page with no session does not read again, and does not say so', async () => {
  const page = await openFailed({ ok: false, reason: 'No session.' });
  page.now += 1e7; app.refreshTick();
  eq(page.reads.length, 0, 'no read');
  ok(!barWords(page).includes('reads again by itself'), barWords(page));
});

test('Connections says how to read again', () => {
  openPage();
  const words = () => text(app.detailHTML('settings', 'connections', app.modelNow()));
  ok(words().includes('The page reads again by itself.') && !words().includes('Reload the page'), 'Start-SfApp');
  global.ui.source = { kind: 'snapshot' };
  ok(words().includes('Reload the page to read the file again.') && !words().includes('by itself'), 'a file');
});

test('an answer that ran beside an owner action, or for another choice, changes nothing', async () => {
  let page = openPage();
  app.refreshTick(); global.ui.actions++;
  const old = global.ui.entry;
  page.reads[0].answer(entryOf({})); await settle();
  ok(global.ui.entry === old, 'the action came first');
  eq(global.ui.fresh.dueAt, page.now, 'the page reads again at once');
  page = openPage();
  app.refreshTick(); global.ui.repository = 'contoso/other';
  const kept = global.ui.entry;
  page.reads[0].answer(entryOf({})); await settle();
  ok(global.ui.entry === kept, 'another repository');
});

test('the owner action counts from its click, and the next read is due when it ends', async () => {
  const page = openPage();
  global.ui.fresh.dueAt = page.now + 1e9;
  let end;
  global.sendOwnerAction = () => new Promise(resolve => { end = resolve; });
  app.openPart('pause');
  const write = app.onClick({ target: { closest: sel => (sel === '[data-action]' ? { getAttribute: () => 'pause' } : null) } });
  eq(global.ui.actions, 1, 'from the click');
  end({ result: 'done', paused: true, lines: ['x'] });
  await write;
  ok(barWords(page).includes('Pause: On at 4:20 PM'), 'the bar says when it read the pause: ' + barWords(page));
  app.refreshTick(); eq(page.reads.length, 0, 'not while the Pause part is open');
  app.closePart('pause');
  app.refreshTick(); eq(page.reads.length, 1, 'at once after it closes');
});

test('the seconds go on between two reads', () => {
  const page = openPage();
  const el = { textContent: '', getAttribute: () => '2026-12-30T21:19:55Z' };
  document.querySelectorAll = sel => (sel === '[data-age]' ? [el] : []);
  document.visibilityState = 'hidden';
  page.now += 5000; app.refreshTick();
  eq(el.textContent, 'Last read 10 seconds ago', 'ten');
  page.now += 170000; app.refreshTick();
  eq(el.textContent, 'Last read 3 minutes ago', 'minutes');
});

/* ---- a repaint keeps the owner's place ---- */

test('a repaint keeps the scroll, the focus with its text mark, and the opener of a part', () => {
  const page = openPage();
  const control = (tag, attrs, more) => Object.assign({ tagName: tag, attributes: Object.entries(attrs).map(([name, value]) => ({ name, value })), focus(o) { document.activeElement = this; this.focusedWith = o; } }, more);
  // The document before and after the paint: each control is a new element.
  const make = () => ({
    controls: [control('BUTTON', { 'data-a': 'pick', 'data-v': '11' }), control('BUTTON', { 'data-a': 'pick', 'data-v': '11' }), control('INPUT', { id: 'gq' }, { selectionStart: 0, selectionEnd: 0, setSelectionRange(a, b) { this.selectionStart = a; this.selectionEnd = b; } })],
    places: [{ scrollTop: 0, scrollLeft: 0 }],
  });
  let dom = make();
  const old = dom;
  old.places[0].scrollTop = 420;
  Object.assign(old.controls[2], { selectionStart: 2, selectionEnd: 5 });
  document.querySelectorAll = sel => (sel.startsWith('a,button') ? dom.controls : sel.startsWith('#list') ? dom.places : []);
  document.contains = el => dom.controls.includes(el);
  document.activeElement = old.controls[2];
  global.ui.openers = [old.controls[1]];
  Object.defineProperty(page.els.detail, 'innerHTML', { get: () => 'x', set: () => { dom = make(); } });
  global.ui.entry = entryOf({ ci: CI });
  app.repaint();
  ok(dom !== old, 'the paint made new elements');
  eq(dom.places[0].scrollTop, 420, 'the scroll');
  ok(document.activeElement === dom.controls[2], 'the focus');
  eq([dom.controls[2].selectionStart, dom.controls[2].selectionEnd], [2, 5], 'the text mark');
  eq(dom.controls[2].focusedWith, { preventScroll: true }, 'the page does not jump');
  ok(global.ui.openers[0] === dom.controls[1], 'the second of two equal controls is the opener');
});

test('a part that did not change is not written again, and a read never moves the focus', () => {
  const page = openPage();
  let writes = 0, html = page.els.detail.innerHTML;
  Object.defineProperty(page.els.detail, 'innerHTML', { get: () => html, set: v => { writes++; html = v; } });
  let focused = 0;
  document.querySelector = () => ({ focus() { focused++; } });
  app.paint(true);
  eq([writes, focused], [0, 0], 'the same view');
  global.ui.entry = entryOf({ ci: CI });
  app.paint(true);
  eq([writes, focused], [1, 0], 'a new view');
});

run('app one job');
