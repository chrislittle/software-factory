/* SF-APP-1: the Software Factory app, first slice (design section 11).
 *
 * The app's own functions are lifted out of src/app/index.html and driven with
 * the app-snapshot sample (schemas/samples/app-snapshot.json), whose status
 * documents are the job-status samples' shape. A grep of the page would pass
 * while a function reads the wrong field; these tests run the code.
 *
 * What is proven here:
 * - the stage of each job comes from its state label; no state label, or two,
 *   is Not known (CLAUDE.md hard rule 13), and factory:needs-owner marks the
 *   job without changing its stage (design section 5);
 * - a status comment that is missing or cannot be read shows Not known;
 * - Your actions, Problems, Activity and Connections come from the records;
 * - every part that opens closes on its button AND on Escape (hard rule 10).
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, modelOf: fullModel, test, eq, ok, run, REPO } = require('./_harness');

const PAGE = 'src/app/index.html';
const SAMPLE = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-snapshot.json'), 'utf8'));
const JOB_STATUS = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/job-status.json'), 'utf8'));
const JOB_MERGED = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/job-status.merged.json'), 'utf8'));

// SF-APP-MOCKUP-1: the page has many small helpers now, so every function and
// table is lifted into one scope (liftPage); the tables go on the global
// object, so the lifted functions read the page's own tables, not copies.
const app = liftPage(PAGE).app;
const modelOf = (entry, extra) => fullModel(app, entry, extra);
/* The list of Jobs and the open job, as the page paints them. */
const jobsHTML = m => app.listHTML(app.jobsGroups(m), null, 50);
const jobHTML = (entry, issue, extra) => app.detailHTML('jobs', String(issue), modelOf(entry, extra));

const repo = () => JSON.parse(JSON.stringify(SAMPLE.repositories[0]));
const jobOf = (entry, issue) => entry.jobs.find(j => j.issue === issue);

// ---- stage from labels ------------------------------------------------------

test('each state label gives its stage', () => {
  const want = { 'to-sort': 'to-sort', ready: 'ready', building: 'building', review: 'review', ci: 'ci', merged: 'merged', stopped: 'stopped' };
  for (const key of Object.keys(want)) {
    eq(app.stageOf(['worker:pc-claude', 'factory:' + key, 'round:1']).stage, want[key], 'factory:' + key);
  }
  eq(global.STAGE_ORDER.length, 7, 'the seven state labels of design section 4');
});

test('two state labels are Not known, and say which', () => {
  const s = app.stageOf(['factory:ready', 'factory:building']);
  eq(s.stage, 'not-known', 'stage');
  eq(s.why, 'The job ticket has 2 state labels: Ready and Building.', 'why');
});

test('no state label is Not known', () => {
  const s = app.stageOf(['factory:needs-owner', 'complexity:simple']);
  eq(s.stage, 'not-known', 'stage');
  eq(s.needsOwner, true, 'the owner flag is still read');
  eq(s.why, 'The job ticket has no state label.', 'why');
});

test('labels that could not be read are Not known', () => {
  eq(app.stageOf(null).stage, 'not-known', 'null labels');
});

test('factory:needs-owner marks the job and keeps its stage', () => {
  const s = app.stageOf(['factory:ci', 'factory:needs-owner', 'round:2']);
  eq(s.stage, 'ci', 'stage');
  eq(s.needsOwner, true, 'needsOwner');
  eq(app.stageOf(['factory:ci', 'round:2']).needsOwner, false, 'no flag, no wait');
});

test('a label that only starts like a state label is not one', () => {
  eq(app.stageOf(['factory:ready-later']).stage, 'not-known', 'factory:ready-later');
  eq(app.stageOf(['Factory:Ready']).stage, 'not-known', 'another case');
  eq(app.stageOf(['factory:ready', 'factory:paused']).why,
    'The job ticket has 2 state labels, and the step table does not know one of them.', 'an unknown factory label');
});

test('the labels give the same answer as the step table, case by case', () => {
  // tests/fixtures/job-labels.json: tests/unit/StepTable.Tests.ps1 holds
  // Get-SfJobLabelState to the same cases.
  const cases = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/job-labels.json'), 'utf8')).cases;
  ok(cases.length > 15, 'the fixture has its cases');
  let checked = 0;
  for (const c of cases) {
    const s = app.stageOf(c.labels);
    eq(s.stage !== 'not-known', c.known, c.name + ': known');
    eq(s.needsOwner, c.needsOwner, c.name + ': needsOwner');
    if (c.known) {
      eq(s.stage, c.state, c.name + ': state');
      eq(s.round, c.round, c.name + ': round');
    } else {
      eq(s.round, null, c.name + ': no round is guessed');
      ok(s.why, c.name + ': says why');
    }
    checked++;
  }
  eq(checked, cases.length, 'every case');
});

// ---- the status comment ------------------------------------------------------

test('a status the reader accepted is shown', () => {
  const s = app.statusOf({ result: 'ok', document: JOB_STATUS, reason: null, commentLink: null, updatedAt: null });
  eq(s.known, true, 'known');
  eq(s.doc.reason, 'The security reviewer runs on the head commit.', 'reason');
});

test('a missing status comment is Not known, with why', () => {
  const s = app.statusOf({ result: 'none', document: null, reason: null });
  eq(s.known, false, 'known');
  eq(s.why, 'The job ticket has no status yet.', 'why');
});

test('a status the reader refused is Not known, with the reader\'s reason', () => {
  const s = app.statusOf({ result: 'not-known', document: null, reason: 'Not known: the status block is not valid JSON.' });
  eq(s.known, false, 'known');
  eq(s.why, 'The status block is not valid JSON.', 'why');
});

test('a version 1 status comment is still shown: the reader still reads it (SF-READ-WAIT-1)', () => {
  // The coordinator wrote version 1 before SF-READ-WAIT-1; the factory's
  // reader accepts it and leaves it as it was, so a snapshot can hold one.
  const v1 = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/job-status/version-1.json'), 'utf8'));
  eq(v1.schemaVersion, 1, 'the fixture is version 1');
  eq(JOB_STATUS.schemaVersion, 6, 'the sample is version 6');
  const s = app.statusOf({ result: 'ok', document: v1, reason: null, commentLink: null, updatedAt: null });
  eq(s.known, true, 'known');
  eq(s.doc.reason, v1.reason, 'reason');
});

test('a version 2 status comment is still shown: the reader still reads it (SF-DONE-MEANS-1)', () => {
  // The coordinator wrote version 2 before SF-DONE-MEANS-1, with no doneMeans.
  // The factory's reader accepts it and leaves it as it was.
  const v2 = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/job-status/version-2.json'), 'utf8'));
  eq(v2.schemaVersion, 2, 'the fixture is version 2');
  eq(Object.prototype.hasOwnProperty.call(v2, 'doneMeans'), false, 'the fixture has no doneMeans');
  const s = app.statusOf({ result: 'ok', document: v2, reason: null, commentLink: null, updatedAt: null });
  eq(s.known, true, 'known');
  eq(s.doc.reason, v2.reason, 'reason');
});

test('a version 3 status comment is still shown: the reader still reads it (SF-READ-WAIT-TIME-1)', () => {
  // The coordinator wrote version 3 before SF-READ-WAIT-TIME-1, with no times.
  const v3 = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/job-status/version-3.json'), 'utf8'));
  eq(v3.schemaVersion, 3, 'the fixture is version 3');
  eq(Object.prototype.hasOwnProperty.call(v3, 'readWaitAt'), false, 'the fixture has no readWaitAt');
  const s = app.statusOf({ result: 'ok', document: v3, reason: null, commentLink: null, updatedAt: null });
  eq(s.known, true, 'known');
  eq(s.doc.reason, v3.reason, 'reason');
});

test('a version 4 status comment is still shown: the reader still reads it (SF-GUARD-STALE-LOOP-1)', () => {
  // The coordinator wrote version 4 before SF-GUARD-STALE-LOOP-1, with no staleHead.
  const v4 = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/job-status/version-4.json'), 'utf8'));
  eq(v4.schemaVersion, 4, 'the fixture is version 4');
  eq(Object.prototype.hasOwnProperty.call(v4, 'staleHead'), false, 'the fixture has no staleHead');
  const s = app.statusOf({ result: 'ok', document: v4, reason: null, commentLink: null, updatedAt: null });
  eq(s.known, true, 'known');
  eq(s.doc.reason, v4.reason, 'reason');
});

test('a version 5 status comment is still shown: the reader still reads it (SF-READY-TO-MERGE-1)', () => {
  // The coordinator wrote version 5 before SF-READY-TO-MERGE-1, with no ownerMerge.
  const v5 = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/job-status/version-5.json'), 'utf8'));
  eq(v5.schemaVersion, 5, 'the fixture is version 5');
  eq(Object.prototype.hasOwnProperty.call(v5, 'ownerMerge'), false, 'the fixture has no ownerMerge');
  const s = app.statusOf({ result: 'ok', document: v5, reason: null, commentLink: null, updatedAt: null });
  eq(s.known, true, 'known');
  eq(s.doc.reason, v5.reason, 'reason');
});

test('a version 6 status comment, with what "done" means, is shown (SF-DONE-MEANS-1, SF-READY-TO-MERGE-1)', () => {
  // Changed on purpose by SF-READY-TO-MERGE-1: version 6 was a shape the
  // app did not read. The step table writes version 6 now.
  eq(JOB_STATUS.schemaVersion, 6, 'the sample is version 6');
  eq(JOB_STATUS.doneMeans.answer, 'written', 'the sample holds a written answer');
  const s = app.statusOf({ result: 'ok', document: JOB_STATUS, reason: null, commentLink: null, updatedAt: null });
  eq(s.known, true, 'known');
  eq(s.doc.reason, JOB_STATUS.reason, 'reason');
  eq(JOB_MERGED.schemaVersion, 6, 'the merged sample is version 6');
  eq(app.statusOf({ result: 'ok', document: JOB_MERGED, reason: null }).known, true, 'the merged sample');
});

test('a status with a shape the app does not read is Not known', () => {
  for (const bad of [
    Object.assign({}, JOB_STATUS, { schemaVersion: 7 }),
    Object.assign({}, JOB_STATUS, { schemaVersion: '6' }),
    Object.assign({}, JOB_STATUS, { schemaVersion: 0 }),
    Object.assign({}, JOB_STATUS, { state: 'flying' }),
    Object.assign({}, JOB_STATUS, { needsOwner: 'yes' }),
    null,
  ]) {
    eq(app.statusOf({ result: 'ok', document: bad, reason: null }).known, false, JSON.stringify(bad && bad.state));
  }
  eq(app.statusOf(undefined).known, false, 'no status object');
});

// ---- one job -----------------------------------------------------------------

test('a job view shows the job-status merged sample', () => {
  // The document is the job-status sample itself, on a job ticket with the
  // same issue and state labels, so the app reads the schema's own shape.
  const entry = repo();
  const job = jobOf(entry, 43);
  job.issue = JOB_MERGED.issue;
  job.status.document = JSON.parse(JSON.stringify(JOB_MERGED));
  entry.pullRequests[1].closesIssues = [JOB_MERGED.issue];
  const v = app.jobView(job, entry.pullRequests);
  eq(v.stage, 'merged', 'stage');
  eq(v.item, JOB_MERGED.item, 'item from the status');
  eq(v.reason, JOB_MERGED.reason, 'reason from the status');
  eq(v.review, 'SHIP', 'review in words');
  eq(v.disagree, null, 'labels and status agree');
  eq(v.ciResult, 'Passed', 'CI result in words');
  // Pull request 50 also says that it closes this issue. It is not the job's
  // (SF-APP-ONE-JOB-1).
  eq(v.pulls.map(p => p.number), [51], 'the pull request of the job');
  eq(v.pulls[0].runs, ['Success'], 'its CI result runs in words');
  eq(v.otherPulls.map(p => p.number), [50], 'the other one that closes the issue');
});

test('a job with no status comment shows Not known for every status field', () => {
  const entry = repo();
  const v = app.jobView(jobOf(entry, 45), entry.pullRequests);
  eq(v.stage, 'ready', 'the labels still give the stage');
  eq(v.statusKnown, false, 'statusKnown');
  eq(v.item, null, 'no item ID is guessed');
  eq(v.ciResult, 'Not known', 'CI result');
  eq(v.review, 'Not known', 'review');
});

test('the item ID of a title is the same as the coordinator reads, case by case (SF-STATUS-NO-ITEM-1)', () => {
  // tests/unit/StepTable.Tests.ps1 holds Get-SfJobItemId to the same cases.
  const doc = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/job-ticket-titles.json'), 'utf8'));
  ok(doc.cases.length > 5, 'the fixture has its cases');
  for (const c of doc.cases) { eq(app.itemOfTitle(c.title), c.item, c.name); }
});

test('a job that waits for the owner and names no backlog item shows that reason (SF-STATUS-NO-ITEM-1)', () => {
  const words = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/job-ticket-titles.json'), 'utf8')).words;
  const entry = repo();
  const job = jobOf(entry, 45);
  job.labels = ['factory:ready', 'factory:needs-owner'];
  const view = title => { job.title = title; return app.jobView(job, entry.pullRequests); };
  const text = title => { job.title = title; return app.actionsOf(app.boardOf(entry)).find(a => a.issue === 45).text; };
  eq(view('a demo item').ownerReason, words, 'the job view');
  eq(text('a demo item'), words, 'Your actions');
  eq(view('SF-DEMO-1: a demo item').ownerReason, null, 'a title with an item ID');
  eq(view('').ownerReason, words, 'an empty title that GitHub gave');
  eq(view(null).ownerReason, null, 'a title that was not read is not "no item"');
  job.labels = ['factory:ready'];
  eq(view('a demo item').ownerReason, null, 'a job that does not wait for the owner');
});

// Changed on purpose in review round 1: the stored reason came first. The
// coordinator cannot write a new status while the title has no item ID, so the
// app went on to show a reason that the owner had solved.
test('the reason of a job that waits for the owner, one rule with the step table (SF-STATUS-NO-ITEM-1)', () => {
  // tests/unit/StepTable.Tests.ps1 holds Get-SfNextStep to the same cases.
  const doc = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/job-ticket-titles.json'), 'utf8'));
  ok(doc.reasons.length > 4, 'the fixture has its cases');
  for (const c of doc.reasons) {
    const entry = repo();
    const job = entry.jobs.find(j => j.status && j.status.document);
    job.labels = ['factory:' + c.state, 'round:1', 'factory:needs-owner'];
    job.title = c.title;
    Object.assign(job.status.document, { state: c.state, needsOwner: true, reason: c.statusReason });
    if (c.status === 'merged' || c.status === 'ci') { Object.assign(job.status.document, { state: c.status, needsOwner: c.waits === true }); }
    else if (c.status) { Object.assign(job.status, { result: c.status, document: null }); }
    eq(app.jobView(job, entry.pullRequests).ownerReason, c.reason, c.name);
  }
  const entry = repo();
  const job = entry.jobs.find(j => j.status && j.status.document);
  job.labels = ['factory:ci', 'round:2', 'factory:needs-owner'];
  job.title = 'a demo item';
  job.status.document.needsOwner = false;
  eq(app.jobView(job, entry.pullRequests).ownerReason, doc.words, 'a status that shows no wait');
  job.labels = ['factory:stopped', 'round:2', 'factory:needs-owner'];
  eq(app.jobView(job, entry.pullRequests).ownerReason, null, 'the title is no reason for a stopped job');
  job.labels = ['factory:merged', 'round:2', 'factory:needs-owner'];
  eq(app.jobView(job, entry.pullRequests).ownerReason, doc.words, 'a merge that no status comment shows');
});

test('a status that names another state than the label is a problem', () => {
  const entry = repo();
  const job = jobOf(entry, 42);
  job.labels = ['factory:ci', 'round:2'];
  const v = app.jobView(job, entry.pullRequests);
  eq(v.stage, 'ci', 'the label holds the state (design section 4)');
  eq(v.disagree, 'The status says Review. The labels say CI.', 'disagree');
});

// SF-OWNER-WAIT-REASON-1: the status keeps needsOwner false beside the label
// while the reason of the wait is not found yet, so the label gives the wait.
// SF-APP-DESIGN-A-1: the copy of the status comment is gone, so the state of the
// job says it.
test('the job view takes the wait for the owner from the label', () => {
  const entry = repo();
  const line = (labels, field) => {
    const job = jobOf(entry, 42);
    job.labels = labels;
    job.status.document.needsOwner = field;
    return /<span class="state( you)?">([^<]*)</.exec(jobHTML(entry, 42)).slice(1).join('|');
  };
  const plain = ['factory:review', 'round:2'];
  const waits = plain.concat('factory:needs-owner');
  eq(line(waits, false), ' you|Waits for you', 'label on, field false');
  eq(line(waits, true), ' you|Waits for you', 'label on, field true');
  eq(line(plain, true), '|Security pass', 'label off, field true');
  eq(line(plain, false), '|Security pass', 'label off, field false');
  eq(line(null, true), ' you|Not known', 'labels not read, field true');
  eq(line(null, false), ' you|Not known', 'labels not read, field false');
});

test('a work type comes from one worker label, then the status', () => {
  eq(app.workTypeOf(['worker:pc-claude'], null), 'pc-claude', 'label');
  eq(app.workTypeOf(['worker:a', 'worker:b'], null), null, 'two labels');
  eq(app.workTypeOf(['worker:a', 'worker:b'], { workType: 'copilot-agent' }), null, 'two labels are Not known, even with a status');
  eq(app.workTypeOf([], { workType: 'copilot-agent' }), 'copilot-agent', 'status');
  eq(app.workTypeOf([], null), null, 'none');
});

test('a CI result run that is not completed is not a conclusion', () => {
  eq(app.runWords({ status: 'in_progress', conclusion: null }), 'In progress', 'in progress');
  eq(app.runWords({ status: 'completed', conclusion: 'cancelled' }), 'Cancelled', 'cancelled');
  eq(app.runWords({ status: 'completed', conclusion: 'something-new' }), 'Not known', 'a conclusion the app does not know');
  eq(app.runWords({ status: 'completed', conclusion: 'success' }), 'Success', 'success');
});

// ---- the list of Jobs -------------------------------------------------------------

test('the board puts each sample job in its stage, and Not known apart', () => {
  const b = app.boardOf(repo());
  eq(b.known, true, 'known');
  const where = {};
  for (const col of b.columns) { for (const j of col.jobs) { where[j.issue] = col.key; } }
  eq(where, { 49: 'to-sort', 45: 'ready', 47: 'building', 42: 'review', 44: 'ci', 43: 'merged', 48: 'stopped', 46: 'not-known' }, 'stage of each job');
  const ci = b.columns.find(c => c.key === 'ci');
  eq(ci.waiting, 1, 'CI has one job that waits for the owner');
  eq(b.columns.find(c => c.key === 'review').waiting, 0, 'Review has none');
});

test('the Not known column is there only when a job is Not known', () => {
  const entry = repo();
  entry.jobs = entry.jobs.filter(j => j.issue !== 46);
  eq(app.boardOf(entry).columns.some(c => c.key === 'not-known'), false, 'no Not known column');
});

test('a failed issues read is Not known, never an empty board', () => {
  const b = app.boardOf(SAMPLE.repositories[1]);
  eq(b.known, false, 'known');
  eq(b.why, 'GitHub answered HTTP 403 for the issues of contoso/second-target.', 'why');
  for (const place of ['jobs', 'backlog', 'history']) {
    const m = modelOf(SAMPLE.repositories[1]), html = app.listHTML(app.groupsOf(place, m), null, 50);
    ok(html.includes('Not known') && html.includes(b.why), place + ' says Not known, and why');
    ok(!/No job|None|Nothing waits/.test(html), place + ' never says there is no job');
    ok(app.detailHTML(place, null, m).includes('Not known'), place + ': the right side too');
  }
});

test('a job that waits for the owner is in Your actions, first in the list, and says so', () => {
  const m = modelOf(repo()), first = app.jobsGroups(m)[0];
  eq([first.title, first.rows.map(r => r.id)], ['Your actions', ['44']], 'the first group');
  eq(app.jobsGroups(m).slice(1).some(g => g.rows.some(r => r.id === '44')), false, 'and in no other group');
  ok(jobHTML(repo(), 44).includes('Your action'), 'the open job has the part Your action');
  ok(!jobHTML(repo(), 42).includes('Your action'), 'another job has none');
});

// ---- Your actions, Problems and Activity ------------------------------------------------------------

test('Your actions holds exactly the jobs that wait for the owner', () => {
  const acts = app.actionsOf(app.boardOf(repo()));
  eq(acts.map(a => a.issue), [44], 'issues');
  eq(acts[0].text, 'The CI result run on the head commit ended as cancelled. The job waits for the owner.', 'the reason from the status');
});

test('a job that waits with no readable status still reaches Your actions', () => {
  const entry = repo();
  const job = jobOf(entry, 45);
  job.labels.push('factory:needs-owner');
  // Changed on purpose by SF-STATUS-NO-ITEM-1: a title with no item ID is a
  // reason of its own, so this job ticket gets one.
  job.title = 'SF-DEMO-45: ' + job.title;
  const acts = app.actionsOf(app.boardOf(entry));
  const a = acts.find(x => x.issue === 45);
  ok(a, 'job #45 is in Your actions');
  eq(a.text, 'The job waits for the owner. The reason is Not known: the job ticket has no status yet.', 'text');
});

// SF-SECURITY-PASS-STALL-1: a guard refusal that no later run clears makes the
// job wait for the owner. The labels and the status document come from the
// step table itself: tests/unit/StepTable.Tests.ps1 holds the fixture to what
// Get-SfNextStep writes for the SR-06 job (a risky path, no risk: label, no
// security pass on record). Before the item, that job was a plain wait at CI,
// and Your actions did not list it.
test('the SR-06 job: the owner flag of the step table reaches Your actions with the guard reason', () => {
  const stall = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/job-status/security-pass-stall.json'), 'utf8'));
  ok(stall.labels.includes('factory:needs-owner'), 'the step table wrote the owner flag');
  ok(stall.status.needsOwner === true, 'the status shows the wait');
  const entry = repo();
  const job = jobOf(entry, 42);
  ok(!app.actionsOf(app.boardOf(entry)).some(x => x.issue === 42), 'job #42 does not wait for the owner in the sample');
  job.labels = stall.labels.slice();
  job.status = { result: 'ok', document: stall.status };
  const acts = app.actionsOf(app.boardOf(entry));
  const a = acts.find(x => x.issue === 42);
  ok(a, 'job #42 is in Your actions');
  eq(a.text, 'The guard refused the merge. Security pass: the branch changes a risky path, and no security pass is on record.', 'the guard reason');
  eq(a.stage, 'CI', 'the job keeps its stage');
  // The same job as the step table wrote it before the item: a plain wait.
  job.labels = stall.labels.filter(l => l !== 'factory:needs-owner');
  job.status = { result: 'ok', document: Object.assign({}, stall.status, { needsOwner: false }) };
  ok(!app.actionsOf(app.boardOf(entry)).some(x => x.issue === 42), 'a plain wait is not in Your actions');
});

test('Problems lists each Not known and each failed read', () => {
  const entry = repo();
  const probs = app.problemsOf(app.boardOf(entry), entry);
  const texts = probs.map(p => p.text);
  ok(texts.includes('Job #46: the state is Not known. The job ticket has 2 state labels: Ready and Building.'), 'two state labels');
  ok(texts.includes('Job #47: the status is Not known. The status block is not valid JSON.'), 'refused status');
  ok(texts.includes('Work-type registry: Not known. GitHub answered HTTP 502 for the work-type registry.'), 'failed read');
  eq(probs.length, 3, 'nothing else: a missing status comment alone is not a problem');
});

test('SF-CONTROL-ISSUE-JOBS-1: with no settings file read, Problems says the control issue can show as a job ticket', () => {
  // The snapshot leaves out the two issues that the settings file names.
  // With no such file read, it leaves out none, and the page says so.
  const line = 'Control issue and lock issue: Not known. The app has no settings file that it can read, so each of the two can show as a job ticket.';
  const says = e => app.problemsOf(app.boardOf(e), e).filter(p => p.text === line).length;
  const entry = repo();
  eq(says(entry), 0, 'the settings file was read');
  entry.settings = { result: 'not-known', document: null, reason: 'The settings file is refused.' };
  eq(says(entry), 1, 'the reader refused the file');
  entry.settings = { result: 'none', document: null, reason: null };
  eq(says(entry), 1, 'there is no file');
  // No job is hidden, and the control issue shows with a state that is Not known.
  entry.jobs.push(Object.assign({}, jobOf(entry, 45), { issue: 1, labels: ['factory:paused'] }));
  const board = app.boardOf(entry);
  eq(board.jobs.length, entry.jobs.length, 'every issue of the snapshot is on the board');
  eq(board.jobs.find(j => j.issue === 1).stage, 'not-known', 'the control issue has no state of a job');
  entry.jobs = [];
  eq(says(entry), 0, 'no job ticket shows');
  entry.jobs = null;
  eq(says(entry), 0, 'the issues were not read');
});

test('SF-CONTROL-ISSUE-JOBS-1: Problems names each issue that the snapshot left out with a job state', () => {
  const entry = repo();
  const before = app.problemsOf(app.boardOf(entry), entry).length;
  const why = 'Issue #42 has the label of a job state.';
  entry.leftOutIssues = [{ issue: 42, link: 'https://github.com/contoso/target/issues/42', reason: why }];
  const probs = app.problemsOf(app.boardOf(entry), entry);
  eq(probs.length, before + 1, 'one more problem');
  const mine = probs.find(p => p.text === why);
  eq(mine.link, 'https://github.com/contoso/target/issues/42', 'the link of the issue');
  eq(mine.issue, undefined, 'the board has no such job to open');
  const m = modelOf(entry), row = app.problemRows(m).find(r => r.text === why);
  const html = app.detailHTML('jobs', row.id, m);
  ok(html.includes(why) && html.includes('Open the issue on GitHub'), 'the words and the link show');
  ok(!html.includes('Open the job ticket on GitHub'), 'the page does not say that it is a job ticket');
  // The other problems keep their words.
  const job = app.problemRows(m).find(r => r.issue);
  ok(app.detailHTML('jobs', job.id, m).includes('Open the job ticket on GitHub'), 'a problem of a job');
  // A version 1 snapshot has no such list, and null is a list not known.
  for (const none of [undefined, null, []]) {
    entry.leftOutIssues = none;
    eq(app.problemsOf(app.boardOf(entry), entry).length, before, 'no problem for ' + JSON.stringify(none));
  }
});

test('a failed read is a problem, whatever its document says', () => {
  // The second sample repository: the issues read failed. Its document part
  // does not repeat the failure, so only the read can make the problem.
  const entry = JSON.parse(JSON.stringify(SAMPLE.repositories[1]));
  const probs = app.problemsOf(app.boardOf(entry), entry);
  eq(probs.map(p => p.text), ['Issues: Not known. GitHub answered HTTP 403 for the issues of contoso/second-target.'], 'problems');
  entry.reads.pullRequests = { result: 'failed', readAt: '2026-11-28T12:01:02Z', reason: 'GitHub answered HTTP 500.' };
  eq(app.problemsOf(app.boardOf(entry), entry).length, 2, 'a second failed read is a second problem');
});

test('a source that read nothing is a problem; no repository chosen yet is not', () => {
  const why = 'The app cannot read GitHub yet. SF-APP-PROBE-1 proves how.';
  eq(app.problemsOf(app.boardOf(null, why), null), [{ text: why, link: null }], 'a read that failed');
  eq(app.problemsOf(app.boardOf(null), null), [], 'nothing chosen');
  eq(app.boardOf(null).why, 'The app has no chosen repository.', 'the page still says why it is empty');
});

test('the count of Your actions says Not known when the jobs could not be read', () => {
  const unread = modelOf(SAMPLE.repositories[1]);
  eq(unread.board.known, false, 'the job tickets were not read');
  const nav = app.navHTML('jobs', null);
  ok(nav.includes('Your actions: Not known'), 'the top bar says it');
  ok(!/>0</.test(nav + jobsHTML(unread)), 'no count of 0 is guessed');
  eq(jobsHTML(unread).split('HTTP 403').length - 1, 1, 'the list says why, once');
  ok(app.navHTML('jobs', 1).includes('title="Your actions">1<'), 'a read with one action counts 1');
  eq(/class="n"/.test(app.navHTML('jobs', 0)), false, 'a read with no action has no mark');
  const clear = repo();
  clear.jobs = clear.jobs.filter(j => j.issue !== 44);
  ok(/Nothing waits for you/.test(jobsHTML(modelOf(clear))), 'and the list says so');
});

test('Activity lists the status writes and merges, newest first', () => {
  const acts = app.activityOf(repo());
  // A merge and the status that records it are one event (the owner's walk of 2026-12-31).
  eq(acts.map(a => a.time), ['2026-11-28T11:40:00Z', '2026-11-28T11:20:00Z', '2026-11-28T10:14:00Z', '2026-11-28T09:30:00Z'], 'times');
  eq(acts[2].text, 'Job #43 merged, with pull request #51.', 'the merge');
  const of = change => { const e = repo(); change(e, e.jobs.find(j => j.issue === 43)); return app.activityOf(e).filter(a => /43|51/.test(a.text)).map(a => a.text); };
  eq(of((e, j) => { j.status.document.state = 'ci'; j.status.document.reason = 'CI runs.'; }), ['Job #43: CI runs.', 'Job #43 merged, with pull request #51.'], 'a status from before the merge is another event');
  eq(of((e, j) => { j.status.document.needsOwner = true; j.status.document.reason = 'Look here.'; }), ['Job #43: Look here.', 'Job #43 merged, with pull request #51.'], 'a merged job that waits for the owner keeps its reason');
  eq(of((e, j) => { j.pullRequest = { result: 'not-known', number: null }; })[1], 'Pull request #51 is merged.', 'a pull request of no known job');
});

// ---- Connections ----------------------------------------------------------------

test('Connections gives each read its time, and Not known for a failed read', () => {
  const entry = repo();
  const rows = app.connectionsOf('snapshot', null, entry, Date.parse('2026-11-28T12:30:00Z'));
  const by = Object.fromEntries(rows.map(r => [r.name, r]));
  eq(by['The read of GitHub'].state, 'Read', 'snapshot');
  eq(by['The read of GitHub'].detail, 'The read of GitHub started at ' + app.localTime(entry.readAt, Date.parse('2026-11-28T12:30:00Z')) + ', 30 minutes ago.', 'snapshot detail');
  eq([by['Issues'].state, by['Issues'].detail], ['Read', ''], 'issues: the time is said one time, at the top');
  eq(by['Work-type registry'].state, 'Not known', 'registry');
  eq(by['Work-type registry'].detail, 'GitHub answered HTTP 502 for the work-type registry.', 'registry detail');
  eq(by['Coordinator'].state, 'Wrote in the last hour', 'coordinator');
  eq(by['Coordinator'].detail, 'It last wrote on a job ticket at ' + app.localTime('2026-11-28T11:40:00Z', Date.parse('2026-11-28T12:30:00Z')) + ', 20 minutes before the read.', 'coordinator detail');
});

test('the coordinator with no write in the last hour says so', () => {
  const entry = repo();
  entry.readAt = '2026-11-28T13:40:01Z';
  const c = app.connectionsOf('snapshot', null, entry, Date.parse('2026-11-28T13:41:00Z')).find(r => r.name === 'Coordinator');
  eq(c.state, 'No write in the last hour', 'state');
});

test('the coordinator is Not known when no status comment was read', () => {
  const entry = repo();
  for (const j of entry.jobs) { j.status = { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null }; }
  const c = app.connectionsOf('snapshot', null, entry, Date.now()).find(r => r.name === 'Coordinator');
  eq(c.state, 'Not known', 'state');
  eq(c.detail, 'The app read no status of a job.', 'detail');
});

test('a read that gave nothing shows Not known with why', () => {
  const live = { result: 'not-known', reason: 'The file is not valid JSON.', repositories: [] };
  const rows = app.connectionsOf('snapshot', live, null, Date.now());
  eq(rows[0].name, 'The read of GitHub', 'name');
  eq(rows[0].state, 'Not known', 'state');
  eq(rows[0].detail, live.reason, 'detail');
  ok(rows.slice(1).every(r => r.state === 'Not known'), 'every read is Not known');
});

test('the window title names the repository', () => {
  eq(app.windowTitle('contoso/target'), 'Software Factory · contoso/target', 'with a repository');
  eq(app.windowTitle(null), 'Software Factory', 'before a choice');
});

test('text from GitHub is escaped', () => {
  const entry = repo();
  jobOf(entry, 42).title = '<img src=x onerror=alert(1)>';
  const html = jobsHTML(modelOf(entry)) + jobHTML(entry, 42);
  ok(!html.includes('<img'), 'no tag from a title');
  ok(html.includes('&lt;img'), 'the title is shown as text');
});

// ---- every part that opens closes (hard rule 10) ----------------------------------

test('each part says Cancel or Close by what it holds', () => {
  // SF-APP-LOCAL-1 added the Pause part: Cancel while it holds the choice,
  // Close once it only shows the answer (tests/js/app-server.test.js).
  // SF-APP-DESIGN-A-1: a job opens beside the list. Its details, one line of
  // What happened and one work type open in it. On a phone the job covers the
  // list, and its button is Back.
  eq(Object.fromEntries(Object.entries(global.PARTS).map(([k, x]) => [k, x.button])),
    { picker: 'Cancel', pause: 'Cancel', details: 'Hide details', event: 'Close', values: 'Show fewer', type: 'Close', detail: 'Back', search: 'Close', toast: 'Close' }, 'the parts that open');
  eq(global.PARTS.pause.button, 'Cancel', 'the Pause part holds a choice that is not saved');
  eq(global.PARTS.pause.doneButton, 'Close', 'the Pause part with its answer only shows information');
});

test('each part has its visible button', () => {
  for (const id of Object.keys(global.PARTS)) {
    const html = app.partHTML(id, '<p>body</p>');
    const m = html.match(/<button[^>]*data-close="([a-z]+)"[^>]*>([^<]*)<\/button>/);
    ok(m, id + ' has a close button');
    eq(m[1], id, id + ' button closes ' + id);
    eq(m[2], global.PARTS[id].button, id + ' button words');
  }
});

function fakeDocument() {
  const listeners = {};
  return {
    listeners,
    addEventListener(type, fn) { (listeners[type] = listeners[type] || []).push(fn); },
    fire(type, ev) { for (const fn of listeners[type] || []) { fn(ev); } },
  };
}

test('Escape closes the part on top, and only that part', () => {
  const doc = fakeDocument();
  const ui = { open: ['picker', 'connections'] };
  const closed = [];
  app.wireParts(doc, ui, id => { closed.push(id); ui.open = ui.open.filter(x => x !== id); });
  let prevented = false;
  doc.fire('keydown', { key: 'Escape', preventDefault() { prevented = true; } });
  eq(closed, ['connections'], 'the top part');
  eq(prevented, true, 'Escape is taken');
  doc.fire('keydown', { key: 'Escape', preventDefault() {} });
  eq(closed, ['connections', 'picker'], 'then the next');
  doc.fire('keydown', { key: 'Escape', preventDefault() {} });
  eq(closed.length, 2, 'nothing open, nothing closes');
});

test('another key closes nothing', () => {
  const doc = fakeDocument();
  const ui = { open: ['picker'] };
  const closed = [];
  app.wireParts(doc, ui, id => closed.push(id));
  doc.fire('keydown', { key: 'Enter', preventDefault() {} });
  eq(closed, [], 'Enter');
  eq(app.keyAction(['picker'], 'Esc'), 'picker', 'the old Esc name of Escape');
  eq(app.keyAction([], 'Escape'), null, 'nothing open');
});

test('the button closes its own part', () => {
  for (const id of Object.keys(global.PARTS)) {
    const doc = fakeDocument();
    const ui = { open: Object.keys(global.PARTS) };
    const closed = [];
    app.wireParts(doc, ui, x => closed.push(x));
    const button = { getAttribute: name => (name === 'data-close' ? id : null) };
    doc.fire('click', { target: { closest: sel => (sel === '[data-close]' ? button : null) } });
    eq(closed, [id], 'the ' + id + ' button');
  }
  const doc = fakeDocument();
  const closed = [];
  app.wireParts(doc, { open: ['picker'] }, x => closed.push(x));
  doc.fire('click', { target: { closest: () => null } });
  eq(closed, [], 'a click elsewhere closes nothing');
});

// ---- a read wait (SF-READ-WAIT-TIME-1, design sections 11 and 14.1) --------

const READ_WAIT = 'Not known: the coordinator could not read its branch. The reads of this job failed in each run since 2026-12-24 09:30 UTC. When GitHub answers and all reads work, the job goes on by itself.';

// The sample's job 47 with the read wait mark, as the step table writes it.
function readWaitEntry(change) {
  const entry = repo();
  const job = jobOf(entry, 47);
  job.labels = ['factory:building', 'worker:pc-claude', 'round:1'];
  job.open = true;
  // The title names the item: a title with none is a reason of its own.
  job.title = 'SF-DEMO-47: a demo item';
  job.status = { result: 'ok', reason: null, commentLink: null, updatedAt: '2026-12-24T12:00:00Z',
    document: Object.assign({}, JOB_STATUS, { issue: 47, state: 'building', needsOwner: false, failedReadRuns: 3,
      failedReadSince: '2026-12-24T09:30:00Z', readWaitAt: '2026-12-24T12:00:00Z', reason: READ_WAIT }) };
  if (change) { change(job); }
  return entry;
}
/* The job in the list Problems of the page Jobs. */
const inProblems = (entry, issue) => app.problemRows(modelOf(entry)).some(r => r.issue === issue);
const READS_FAIL = '<b>The reads of this job fail.</b> ' + READ_WAIT;

test('a job with the read wait mark is in Problems, in the list and in the job view, and not in Your actions', () => {
  const entry = readWaitEntry();
  const board = app.boardOf(entry);
  const v = board.jobs.find(j => j.issue === 47);
  const rows = app.problemsOf(board, entry).filter(p => p.issue === 47);
  eq(rows, [{ text: 'Job #47: ' + READ_WAIT, link: v.link, issue: 47 }], 'one row in Problems, with the reason');
  eq(inProblems(entry, 47), true, 'the list of the page');
  eq(app.actionsOf(board).some(a => a.issue === 47), false, 'not in Your actions: the owner does nothing');
  eq(v.needsOwner, false, 'no mark Waits for the owner');
  const html = jobHTML(entry, 47);
  ok(html.includes(READS_FAIL), 'the job view says it at the top');
  eq(html.includes('Your action'), false, 'the job view has no Your action');
});

test('no read wait shows without its mark, for a status that shows the wait for the owner, or for a job that is over', () => {
  const cases = {
    'failed reads under the limit': j => { j.status.document.readWaitAt = null; j.status.document.failedReadRuns = 2; },
    'a version 3 document': j => { delete j.status.document.readWaitAt; delete j.status.document.failedReadSince; j.status.document.schemaVersion = 3; },
    'a status that says the job waits for the owner': j => { j.status.document.needsOwner = true; },
    'a closed issue': j => { j.open = false; },
    'a merged job': j => { j.labels = ['factory:merged']; Object.assign(j.status.document, { state: 'merged', merge: { commit: 'a'.repeat(40), reviewLink: j.link, ciRunLink: j.link } }); },
    'a stopped job': j => { j.labels = ['factory:stopped']; j.status.document.state = 'stopped'; }
  };
  for (const [name, change] of Object.entries(cases)) {
    const entry = readWaitEntry(change);
    const board = app.boardOf(entry);
    const v = board.jobs.find(j => j.issue === 47);
    eq(app.problemsOf(board, entry).filter(p => p.issue === 47), [], name + ': no row in Problems');
    eq(inProblems(entry, 47), false, name + ': the list of the page');
    eq(jobHTML(entry, 47).includes(READS_FAIL), false, name + ': the job view');
  }
});

// Changed on purpose at the merge with SF-OWNER-WAIT-REASON-1: a failed read
// leaves needsOwner false beside the label, and its reason is in the comment.
test('a job with the owner label and the read wait mark is in Your actions and in Problems', () => {
  const both = readWaitEntry(j => { j.labels.push('factory:needs-owner'); });
  const board = app.boardOf(both);
  const v = board.jobs.find(j => j.issue === 47);
  eq(app.actionsOf(board).filter(a => a.issue === 47).map(a => a.text), ['The job waits for the owner. The job ticket gives no reason.'], 'Your actions: the reason of that wait is not found yet');
  eq(app.problemsOf(board, both).filter(p => p.issue === 47).map(p => p.text), ['Job #47: ' + READ_WAIT], 'Problems: the read that fails');
  eq(inProblems(both, 47), true, 'the list of the page');
  const html = jobHTML(both, 47);
  ok(html.includes('Your action') && html.includes(READS_FAIL), 'the job view has both');
});

// The join with SF-STATUS-NO-ITEM-1: the hourly run does not look at a job that
// waits for its title, so the mark can be old.
test('a job that waits for its title does not show an old read wait', () => {
  const change = title => j => { j.labels.push('factory:needs-owner'); j.title = title; };
  for (const [title, shown] of [['a demo item', false], ['SF-DEMO-1: a demo item', true]]) {
    const entry = readWaitEntry(change(title));
    const board = app.boardOf(entry);
    const v = board.jobs.find(j => j.issue === 47);
    eq(app.problemsOf(board, entry).some(p => p.issue === 47), shown, title + ': Problems');
    eq(jobHTML(entry, 47).includes(READS_FAIL), shown, title + ': the job view');
    eq(app.actionsOf(board).some(a => a.issue === 47 && a.text.includes('names no backlog item')), !shown, title + ': Your actions');
  }
});

run('app');
