/* A job that is ready to merge (SF-READY-TO-MERGE-1, design section 11).
 *
 * The guard allowed the merge, and the owner makes the merge call. The app
 * reads ownerMerge from the status comment. What is proven here:
 * - Your actions and the job panel show "Ready to merge" and the command,
 *   only while the answer is for the head commit of the open pull request;
 * - the command is not trusted: another form, repository, job or pull request
 *   is Not known, and no command shows and none is copied;
 * - the pull request is the job's own one, as the snapshot names it: the text
 *   "Closes #<issue>", that anybody can write, decides nothing;
 * - the label ready-to-merge alone shows nothing;
 * - the button copies the exact command, and a browser that refuses the
 *   clipboard shows the command in a selected field;
 * - the app sends nothing.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftConst, liftPage, test, eq, ok, run, REPO } = require('./_harness');

const PAGE = 'src/app/index.html';
const app = liftPage(PAGE).app;
const STATUS = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/job-status.json'), 'utf8'));
const SAMPLE = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-snapshot.json'), 'utf8'));
const HEAD = '73e8a08' + 'a'.repeat(33);
const COMMAND = 'tools/Merge-SfJob.ps1 -Repository contoso/target -Job 44 -PullRequest 90';

/* Job 44 at CI with an allow for the head of pull request 90. change edits
 * the parts before the entry is made. */
function ready(change) {
  const entry = JSON.parse(JSON.stringify(SAMPLE.repositories[0]));
  const p = {
    entry,
    job: { issue: 44, title: 'SF-DEMO-44: a demo item', link: 'https://github.com/contoso/target/issues/44', open: true, labels: ['factory:ci', 'round:1', 'ready-to-merge'], updatedAt: null, events: [], pullRequest: { result: 'one', number: 90 } },
    doc: Object.assign(JSON.parse(JSON.stringify(STATUS)), { issue: 44, state: 'ci', needsOwner: false, reason: 'The guard allowed the merge.', ownerMerge: { commit: HEAD, pullRequest: 90, command: COMMAND } }),
    pull: Object.assign({}, entry.pullRequests[0], { number: 90, state: 'open', draft: false, headCommit: HEAD, closesIssues: [44], mergedAt: null }),
  };
  entry.repository = 'contoso/target';
  if (change) { change(p); }
  p.job.status = { result: 'ok', document: p.doc, reason: null, commentLink: null, updatedAt: null };
  entry.jobs = [p.job];
  if (p.more) { entry.pullRequests = [p.pull, p.more]; } else if (entry.pullRequests) { entry.pullRequests = p.pull ? [p.pull] : []; }
  return entry;
}
const viewOf = entry => app.boardOf(entry).jobs[0];
const panel = (entry, demo) => app.jobDrawerBody(viewOf(entry), entry, 'overview', demo === true);
const dock = entry => app.dockBody({ known: true, actions: app.actionsOf(app.boardOf(entry)), problems: [], activity: [] }, 'actions', false);

test('Your actions lists the job with "Ready to merge" and the command', () => {
  const acts = app.actionsOf(app.boardOf(ready()));
  eq(acts.map(a => [a.issue, a.text, a.command]), [[44, 'Ready to merge. The review and the tests passed on commit 73e8a08.', COMMAND]], 'the action');
  const html = dock(ready());
  ok(html.includes('Ready to merge. The review and the tests passed on commit 73e8a08.'), 'the words');
  ok(html.includes(COMMAND), 'the command');
});

test('the job panel shows the approved box, its button, and the pill', () => {
  const html = panel(ready());
  for (const words of ['<h3>Your action</h3>', 'Waits for you', 'Ready to merge. The review and the tests passed on commit 73e8a08.',
    'Copy the command. Open PowerShell 7 in your folder of the factory (software-factory). Paste the command and press Enter.']) { ok(html.includes(words), words); }
  ok(/<button type="button" class="btn pri" data-a="copymerge">Copy the merge command<\/button>/.test(html), 'the button');
  ok(!html.includes('Act on GitHub'), 'the owner acts in PowerShell, not on GitHub');
  ok(app.stagePill(viewOf(ready())).includes('Ready to merge'), 'the pill');
  ok(app.stagePill(viewOf(ready())).includes('p-warn'), 'the pill has the colour of the approved picture');
});

test('the job is in "Waits for you" of the Live view and in its counts, the same as in Your actions', () => {
  const entry = ready();
  const other = JSON.parse(JSON.stringify(entry.jobs[0]));
  Object.assign(other, { issue: 50, labels: ['factory:review', 'factory:needs-owner', 'round:1'], status: { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null } });
  entry.jobs.push(other);
  const count = e => {
    const board = app.boardOf(e);
    const all = { workType: 'all', show: 'all', q: '' };
    const you = list => list.reduce((n, s) => n + s.stations.filter(x => x.you).reduce((k, x) => k + x.jobs.length, 0), 0);
    return {
      actions: app.actionsOf(board).length,
      filter: board.jobs.filter(v => app.matchJob(v, { workType: 'all', show: 'you', q: '' })).length,
      columns: board.columns.reduce((n, c) => n + c.waiting, 0),
      stages: you(app.liveStages(board, e, all)),
      places: you(app.placesOf(board, e, all)),
      marks: board.jobs.filter(v => /data-waits="true"/.test(app.tokHTML(v)) && /ev-you/.test(app.tokHTML(v))).length,
      trends: Number(/<b>(\d+)<\/b><span>Waits for you now/.exec(app.sTrends({ board }))[1]),
    };
  };
  const want = n => ({ actions: n, filter: n, columns: n, stages: n, places: n, marks: n, trends: n });
  eq(count(entry), want(2), 'one job with the label and one job that is ready');
  ok(app.tokHTML(app.boardOf(entry).jobs[0]).includes('Ready to merge'), 'the mark says ready');
  ok(app.whereWords(app.boardOf(entry).jobs[0], entry).includes('waits for you'), 'the panel says it too');
  entry.pullRequests[0].headCommit = 'b'.repeat(40);
  eq(count(entry), want(1), 'a command for an old commit counts nowhere');
});

test('a job that is ready comes before a newer job that waits for nobody', () => {
  const entry = ready();
  const newer = JSON.parse(JSON.stringify(entry.jobs[0]));
  Object.assign(newer, { issue: entry.jobs[0].issue + 100, status: { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null } });
  entry.jobs.push(newer);
  const board = app.boardOf(entry);
  const want = [entry.jobs[0].issue, newer.issue];
  eq(board.columns.find(c => c.key === 'ci').jobs.map(v => v.issue), want, 'the column');
});

const NOTHING = [
  ['ownerMerge is null, with the label set by hand', p => { p.doc.ownerMerge = null; }],
  ['a version 5 status comment, with the label set by hand', p => { p.doc.schemaVersion = 5; delete p.doc.ownerMerge; }],
  ['a new commit on the pull request', p => { p.pull.headCommit = 'b'.repeat(40); }],
  ['the pull request is merged', p => { p.pull.state = 'merged'; }],
  ['the pull request is closed', p => { p.pull.state = 'closed'; }],
  ['the job ticket is closed', p => { p.job.open = false; }],
  ['the labels say another stage', p => { p.job.labels = ['factory:merged', 'round:1']; }],
  ['the labels are Not known', p => { p.job.labels = null; }],
  ['the status comment says another stage', p => { p.doc.state = 'review'; }],
  ['the status comment waits for the owner', p => { p.doc.needsOwner = true; }],
];
for (const [name, change] of NOTHING) {
  test('nothing says ready to merge: ' + name, () => {
    const entry = ready(change);
    const html = panel(entry) + dock(entry) + app.stagePill(viewOf(entry));
    eq(viewOf(entry).ownerMerge, null, 'no command');
    ok(!/Ready to merge/.test(html), 'no words');
    ok(!html.includes('copymerge') && !html.includes(COMMAND), 'no button and no command');
  });
}

test('a job with the label "Waits for the owner" shows that wait, and no merge command', () => {
  const entry = ready(p => { p.job.labels.push('factory:needs-owner'); });
  eq(app.actionsOf(app.boardOf(entry)).map(a => /Ready to merge/.test(a.text)), [false], 'one action: the wait');
  ok(!panel(entry).includes('copymerge'), 'no button');
});

const with1 = command => p => { p.doc.ownerMerge.command = command; };
const REFUSED = [
  ['another repository', with1(COMMAND.replace('contoso/target', 'contoso/other'))],
  ['another job', with1(COMMAND.replace('-Job 44', '-Job 45'))],
  ['a job that only starts the same', with1(COMMAND.replace('-Job 44', '-Job 441'))],
  ['another pull request', with1(COMMAND.replace('90', '91'))],
  ['one more command after it', with1(COMMAND + '; Remove-Item x')],
  ['one more line', with1(COMMAND + '\nRemove-Item x')],
  ['a line end after it', with1(COMMAND + '\n')],
  ['a command before it', with1('Remove-Item x; ' + COMMAND)],
  ['another script', with1(COMMAND.replace('Merge-SfJob', 'Other-SfJob'))],
  ['one more parameter', with1(COMMAND + ' -Force')],
  ['a command that is no text', with1(44)],
  ['a commit that is no commit', p => { p.doc.ownerMerge.commit = 'main'; p.pull.headCommit = 'main'; }],
  ['ownerMerge that is no object', p => { p.doc.ownerMerge = COMMAND; }],
  ['a pull request that is not the one of the job, with the text "Closes #44"', p => { p.job.pullRequest = { result: 'none', number: null }; }],
  ['a job whose own pull request is another one', p => { p.job.pullRequest.number = 91; p.more = Object.assign({}, p.pull, { number: 91 }); }],
  ['a snapshot that does not name the pull request of the job', p => { delete p.job.pullRequest; }],
  ['a pull request that is not in the read', p => { p.pull = null; }],
  ['a head commit that was not read', p => { p.pull.headCommit = null; }],
  ['pull requests that could not be read', p => { p.entry.pullRequests = null; }],
];
for (const [name, change] of REFUSED) {
  test('Ready to merge is Not known, with the reason and no command: ' + name, () => {
    const entry = ready(change);
    const act = app.actionsOf(app.boardOf(entry))[0];
    ok(/^Ready to merge: Not known\. The app .+\.$/.test(act.text), 'Your actions says why: ' + act.text);
    eq(act.command, null, 'no command');
    const html = panel(entry) + dock(entry);
    ok(html.includes('Ready to merge: Not known.'), 'the panel says so');
    ok(!html.includes('copymerge'), 'no button');
    ok(!html.includes('Remove-Item') && !html.includes('Merge-SfJob'), 'no command text');
    ok(!/Ready to merge</.test(app.stagePill(viewOf(entry))), 'the pill does not say ready');
  });
}

test('a pull request of the job that is Not known and one that is another have their own reasons', () => {
  const why = change => viewOf(ready(change)).ownerMerge.why;
  eq(why(p => { delete p.job.pullRequest; }), 'The app does not know the pull request of this job.', 'Not known');
  eq(why(p => { p.job.pullRequest = { result: 'none', number: null }; }), 'The app found a merge command for another repository, job or pull request.', 'another one');
});

test('the own pull request of the job counts, also when its text does not name the job ticket', () => {
  eq(viewOf(ready(p => { p.pull.closesIssues = []; })).ownerMerge.known, true, 'known');
});

test('the repository of the command can have another case: GitHub has one repository for both', () => {
  eq(viewOf(ready(with1(COMMAND.replace('contoso/target', 'Contoso/Target')))).ownerMerge.known, true, 'known');
});

test('the demo shows the box with the words of the demo', () => {
  const html = panel(ready(), true);
  ok(html.includes(global.DEMO.readyToMerge), 'the words of the demo');
  ok(!panel(ready()).includes(global.DEMO.readyToMerge), 'only in the demo');
});

// ---- the copy --------------------------------------------------------------------

/* The page with the panel of job 44 open. clipboard is a stand-in. */
function openPage(entry, clipboard) {
  const els = {};
  const page = { els, selected: 0, copied: [] };
  const field = { select() { page.selected++; }, focus() { } };
  global.document = {
    getElementById: id => {
      if (id === 'returns' || id === 'flow') { return null; }
      if (id === 'mergecommand') { return els.parts && els.parts.innerHTML.includes('id="mergecommand"') ? field : null; }
      return els[id] || (els[id] = { id, innerHTML: '', value: '', className: '', focus() { } });
    },
    querySelector: () => null, contains: () => false, activeElement: null, title: '',
  };
  global.window = { matchMedia: () => ({ matches: true }), location: { hash: '' }, history: { replaceState() { } } };
  global.setTimeout = () => 0;
  global.clearTimeout = () => { };
  global.fetch = () => { throw new Error('the page sent a request'); };
  Object.defineProperty(globalThis, 'navigator', { configurable: true, writable: true, value: clipboard === undefined ? {} : { clipboard: { writeText: async text => { page.copied.push(text); await clipboard(text); } } } });
  global.ui = liftConst(PAGE, 'ui');
  Object.assign(global.ui, { source: { kind: 'snapshot' }, list: { result: 'ok', reason: null, repositories: ['contoso/target'] }, repository: 'contoso/target', entry });
  app.paint();
  app.openDrawer('job', { issue: '44', tab: 'overview' });
  return page;
}
const press = () => app.onClick({ target: { closest: sel => (sel === '[data-a]' ? { disabled: false, getAttribute: k => (k === 'data-a' ? 'copymerge' : null) } : null) } });

test('the button copies the exact command, and the page says so', async () => {
  const page = openPage(ready(), async () => { });
  await press();
  eq(page.copied, [COMMAND], 'the clipboard');
  ok(page.els.toasthost.innerHTML.includes('The merge command is in the clipboard.'), 'the message');
  ok(!page.els.parts.innerHTML.includes('id="mergecommand"'), 'no field');
});

for (const [name, clipboard] of [['the browser refuses the clipboard', async () => { throw new Error('NotAllowedError'); }], ['the browser has no clipboard', undefined]]) {
  test(name + ': the panel shows the command in a selected field, and nothing says it is copied', async () => {
    const page = openPage(ready(), clipboard);
    await press();
    const html = page.els.parts.innerHTML;
    ok(html.includes('id="mergecommand"') && html.includes('readonly') && html.includes('value="' + COMMAND + '"'), 'the field');
    ok(html.includes('The browser did not copy the command. Copy it from this field.'), 'the words');
    eq(page.selected, 1, 'the field is selected');
    ok(!((page.els.toasthost || {}).innerHTML || '').includes('in the clipboard'), 'no false message');
  });
}

test('an answer that went old after the paint copies nothing', async () => {
  const entry = ready();
  const page = openPage(entry, async () => { });
  entry.pullRequests[0].headCommit = 'b'.repeat(40);
  await press();
  eq(page.copied, [], 'the clipboard');
});

test('a command that is Not known after the paint copies nothing', async () => {
  const entry = ready();
  const page = openPage(entry, async () => { });
  entry.jobs[0].status.document.ownerMerge.command = COMMAND + ' -Force';
  await press();
  eq(page.copied, [], 'the clipboard');
});

test('the panel closed before the browser refused: no other panel gets the field', async () => {
  let refuse;
  const page = openPage(ready(), () => new Promise((_, no) => { refuse = no; }));
  const done = press();
  app.closePart('job');
  page.els.parts.innerHTML = 'what the owner opened next';
  refuse(new Error('NotAllowedError'));
  await done;
  eq(page.selected, 0, 'nothing selected');
  eq(global.ui.drawer, null, 'no panel');
  eq(page.els.parts.innerHTML, 'what the owner opened next', 'no new paint, which would move the focus');
});

run('app-ready');
