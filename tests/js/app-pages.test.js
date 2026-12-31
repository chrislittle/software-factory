/* SF-APP-DESIGN-A-1: how the five pages open and close (design section 11,
 * hard rule 10). The page's own click, keyboard and input handlers run here
 * over a stand-in document:
 * - each part that opens has a visible way back, and Escape does the same:
 *   the details, a line of What happened, a work type, the search, a dialog,
 *   and on a phone the job that covers the list;
 * - a new selection closes what was open in the old one;
 * - Read again starts one read, or says why it starts none.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, liftConst, modelOf, test, eq, ok, run, REPO } = require('./_harness');

const PAGE = 'src/app/index.html';
const app = liftPage(PAGE).app;
const DEMO = JSON.parse(fs.readFileSync(path.join(REPO, 'src/app/demo/demo-snapshot.json'), 'utf8')).repositories[0];

function setup(phone, extra) {
  const els = {}, on = {};
  global.document = {
    getElementById: id => (els[id] || (els[id] = { id, innerHTML: '', value: '', className: '', scrollTop: 0, focused: 0, focus() { this.focused++; } })),
    querySelector: () => null, contains: () => false, activeElement: null, title: '',
    addEventListener(type, fn) { (on[type] = on[type] || []).push(fn); },
  };
  global.window = { matchMedia: q => ({ matches: phone && q.includes('860') }), location: { hash: '' }, history: { replaceState(a, b, url) { global.window.location.hash = url; } } };
  global.setTimeout = () => 0;
  global.clearTimeout = () => { };
  global.ui = Object.assign(liftConst(PAGE, 'ui'), { source: { kind: 'snapshot' }, entry: JSON.parse(JSON.stringify(DEMO)), repository: DEMO.repository }, extra);
  app.wireParts(global.document, global.ui, app.closePart);
  app.paint();
  const fire = (type, ev) => { for (const fn of on[type] || []) { fn(ev); } };
  const click = attrs => {
    const el = { getAttribute: k => (k in attrs ? attrs[k] : null) };
    const target = { closest: sel => (Object.keys(attrs).some(k => sel === '[' + k + ']') ? el : null) };
    fire('click', { target });
    return app.onClick({ target });
  };
  return { els, click, escape: () => fire('keydown', { key: 'Escape', preventDefault() { } }), type: q => app.onInput({ target: { value: q, getAttribute: k => (k === 'data-i' ? 'gq' : null) } }) };
}
const pick = v => ({ 'data-a': 'pick', 'data-v': String(v) });

/* A small repository, as a first day has it: one job that a builder works on
 * and one that merged, no registry and no settings file that was read. */
function small() {
  const job = (issue, title, labels, open) => ({ issue, title, link: 'https://github.com/contoso/small/issues/' + issue, open, labels, updatedAt: '2026-12-31T09:00:00Z', events: [], pullRequest: { result: 'none', number: null },
    status: { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null } });
  const ok1 = { result: 'ok', readAt: '2026-12-31T10:00:00Z', reason: null }, none = { result: 'none', document: null, reason: null };
  return { repository: 'contoso/small', readAt: '2026-12-31T10:00:00Z', gitHubRequests: 12, reads: { issues: ok1, pullRequests: ok1, ciResultRuns: ok1, settings: ok1, registry: ok1 },
    jobs: [job(5, 'S-1: a first job', ['factory:building', 'round:1'], true), job(6, 'S-2: a second job', ['factory:to-sort'], true), job(4, 'S-0: a merged job', ['factory:merged'], false)], leftOutIssues: [], pullRequests: [], settings: none, registry: none };
}
/* The words of the page, with no button "Show details" or "Hide details". */
const visible = html => html.replace(/<button[^>]*data-a="details"[^>]*>[^<]*<\/button>/g, '').replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim();

// The owner, 2026-12-31: "the work types tab has show details / hide details
// but nothing changes".
test('each page with Show details shows more with it than without it, and no page of Settings or of Releases has it', () => {
  for (const [name, entry] of [['the demo', DEMO], ['a small repository', small()]]) {
    const with1 = [];
    for (const place of global.PLACES.map(x => x.key)) {
      const model = details => modelOf(app, JSON.parse(JSON.stringify(entry)), { details, demo: name === 'the demo', sourceKind: name === 'the demo' ? 'demo' : 'server', now: Date.parse(entry.readAt) });
      for (const id of app.groupsOf(place, model(false)).flatMap(g => g.rows).map(r => r.id)) {
        const simple = app.detailHTML(place, id, model(false)), more = app.detailHTML(place, id, model(true));
        if (!simple.includes('data-a="details"')) { eq(more, simple, name + ', ' + place + ' ' + id + ': with no button, nothing differs'); continue; }
        with1.push(place);
        ok(visible(more).length > visible(simple).length + 40 && visible(more) !== visible(simple), name + ', ' + place + ' ' + id + ': the details add something');
      }
    }
    eq([...new Set(with1)].sort(), ['backlog', 'history', 'jobs'], name + ': the pages that show a job');
  }
});

test('Show details opens and closes with its button and with Escape', () => {
  for (const back of ['button', 'escape']) {
    const p = setup(false);
    p.click(pick(109));
    ok(!p.els.detail.innerHTML.includes('<h2>Details</h2>'), 'the simple view first');
    p.click({ 'data-a': 'details' });
    ok(p.els.detail.innerHTML.includes('<h2>Details</h2>') && p.els.detail.innerHTML.includes('>Hide details<'), 'the details, with the way back');
    if (back === 'button') { p.click({ 'data-a': 'details' }); } else { p.escape(); }
    ok(!p.els.detail.innerHTML.includes('<h2>Details</h2>') && p.els.detail.innerHTML.includes('>Show details<'), back + ' closes them');
    ok(p.els.detail.innerHTML.includes('<span>Job 109</span>'), 'the job stays open');
  }
});

// SF-APP-DESIGN-A-1: each line opens and closes by itself, so the owner can
// compare two of them. Before, the second line closed the first one.
test('each line of What happened opens and closes by itself, and Escape closes the newest one', () => {
  const p = setup(false);
  p.click(pick(109));
  const keys = () => [...p.els.detail.innerHTML.matchAll(/data-a="event" data-v="([^"]+)" aria-expanded="(true|false)"/g)].map(m => [m[1], m[2]]);
  const all = keys();
  ok(all.length > 2 && all.every(k => k[1] === 'false'), 'each line is closed: ' + JSON.stringify(all));
  p.click({ 'data-a': 'event', 'data-v': all[0][0] });
  eq(keys().filter(k => k[1] === 'true').map(k => k[0]), [all[0][0]], 'the first line is open');
  p.click({ 'data-a': 'event', 'data-v': all[1][0] });
  const open = () => keys().filter(k => k[1] === 'true').map(k => k[0]);
  eq(open(), [all[0][0], all[1][0]], 'both are open');
  p.click({ 'data-a': 'details' });
  eq(open(), [all[0][0], all[1][0]], 'Show details closes no line');
  p.escape();
  ok(!p.els.detail.innerHTML.includes('<h2>Details</h2>') && open().length === 2, 'Escape closes what opened last: the details');
  p.escape();
  eq(open(), [all[0][0]], 'then the second line');
  p.click({ 'data-a': 'event', 'data-v': all[1][0] });
  p.click({ 'data-a': 'event', 'data-v': all[0][0] });
  eq([open(), global.ui.open, global.ui.event], [[all[1][0]], ['event'], [all[1][0]]], 'the button of the first line closes only that line');
  p.escape();
  eq([open(), global.ui.open, global.ui.event], [[], [], []], 'none is open');
  p.click({ 'data-a': 'event', 'data-v': all[0][0] });
  p.click(pick(98));
  eq([global.ui.open, global.ui.event], [[], []], 'another job starts with each line closed');
});

test('a long list of Settings opens in its row with Show all, and Show fewer and Escape close it', () => {
  for (const back of ['button', 'escape']) {
    const p = setup(false), button = { 'data-a': 'values', 'data-v': 'The risky paths of the factory' };
    p.click({ 'data-a': 'nav', 'data-s': 'settings' });
    p.click(pick('safety'));
    const last = global.RISKY_PATH_FLOOR[global.RISKY_PATH_FLOOR.length - 1], html = () => p.els.detail.innerHTML;
    ok(html().includes('>Show all ' + global.RISKY_PATH_FLOOR.length + '<') && !html().includes(last), 'closed: ' + back);
    p.click(button);
    ok(html().includes(last) && html().includes('aria-expanded="true">Show fewer<'), 'open, with its way back');
    if (back === 'button') { p.click(button); } else { p.escape(); }
    ok(!html().includes(last) && html().includes('<h1>Safety</h1>'), back + ' closes it, and the page stays');
    eq([global.ui.open, global.ui.values], [[], []], 'nothing is open');
  }
});

test('a work type opens in Settings, with Close and Escape', () => {
  const p = setup(false);
  p.click({ 'data-a': 'nav', 'data-s': 'settings' });
  p.click(pick('work-types'));
  p.click({ 'data-a': 'type', 'data-v': 'claude-code-pc-builder' });
  ok(p.els.detail.innerHTML.includes('data-close="type"'), 'its Close button');
  p.escape();
  ok(!p.els.detail.innerHTML.includes('data-close="type"') && global.ui.place === 'settings', 'Escape closes it, and the page stays');
});

test('another job and another page start with the simple view', () => {
  // With no part open before: only the click itself says who selected the job.
  setup(false).click(pick(109));
  eq(global.ui.chosenByPage.jobs, null, 'the owner selected it');
  const p = setup(false);
  p.click({ 'data-a': 'details' });
  p.click(pick(109));
  eq(global.ui.open, [], 'another job');
  eq(global.window.location.hash, '#jobs/109', 'the address names it');
  eq(global.ui.chosenByPage.jobs, null, 'the owner selected it: no read moves it');
  p.click({ 'data-a': 'details' });
  p.type('the');
  p.click({ 'data-a': 'nav', 'data-s': 'history' });
  eq([global.ui.open, global.ui.search, global.ui.place], [[], '', 'history'], 'another page');
  p.click({ 'data-a': 'nav', 'data-s': 'jobs' });
  ok(p.els.detail.innerHTML.includes('<span>Job 109</span>'), 'Jobs still has the job that was open');
});

test('Find a job takes the place of the list; Close, Escape and an empty field give the list back', () => {
  const p = setup(false);
  const isList = () => p.els.rows.innerHTML.includes('Your actions');
  for (const back of [() => p.click({ 'data-close': 'search' }), () => p.escape(), () => p.type('')]) {
    p.type('export');
    ok(!isList() && p.els.rows.innerHTML.includes('data-close="search"'), 'the results, with Close');
    p.click(pick(112));
    ok(!isList() && p.els.detail.innerHTML.includes('<span>Job 112</span>'), 'a result opens, and the results stay');
    back();
    ok(isList() && global.ui.search === '', 'the list again');
  }
});

test('on a phone a job covers the list, and its Back button and Escape go back; on a wide page nothing covers', () => {
  for (const back of ['button', 'escape']) {
    const p = setup(true);
    eq(p.els.work.className, 'work', 'the list first');
    p.click(pick(109));
    eq(p.els.work.className, 'work open', 'the job covers it');
    ok(p.els.detail.innerHTML.includes('data-close="detail">Back to all jobs<'), 'with its way back');
    p.click({ 'data-a': 'details' });
    if (back === 'button') { p.click({ 'data-close': 'detail' }); } else { p.escape(); ok(p.els.work.className === 'work open', 'Escape closes the details first'); p.escape(); }
    eq(p.els.work.className, 'work', back + ' goes back to the list');
  }
  const wide = setup(false);
  wide.click(pick(109));
  eq([wide.els.work.className, global.ui.open], ['work', []], 'a wide page');
});

test('a dialog takes the focus when it opens, and a new read does not move it', () => {
  const p = setup(false, { source: { kind: 'server' }, served: true });
  const first = { focused: 0, focus() { this.focused++; } };
  global.document.querySelector = sel => (sel.includes('[data-part="pause"]') ? first : null);
  p.click({ 'data-open': 'pause' });
  eq(first.focused, 1, 'the first control of the dialog');
  app.paint(true);
  eq(first.focused, 1, 'a read paints, and the focus stays where the owner put it');
});

test('"It closes job N" of a pull request opens that job, and is text when the read does not hold it', () => {
  for (const phone of [false, true]) {
    const p = setup(phone), pull = global.ui.entry.pullRequests.find(x => x.state === 'open' && x.closesIssues.length), n = pull.closesIssues[0];
    pull.closesIssues = [n, 9999];
    p.click({ 'data-a': 'nav', 'data-s': 'settings' });
    p.click(pick('repository'));
    ok(p.els.detail.innerHTML.includes('It closes <button type="button" class="link" data-a="job" data-v="' + n + '">job ' + n + '</button>, job 9999.'), 'the sentence, with its button');
    p.click({ 'data-a': 'job', 'data-v': String(n) });
    ok(p.els.detail.innerHTML.includes('<span>Job ' + n + '</span>'), 'the job is open');
    eq([global.ui.place, global.ui.sel.settings, global.window.location.hash, p.els.work.className], ['jobs', 'repository', '#jobs/' + n, phone ? 'work open' : 'work'], 'the page, the part of Settings that stays, the address, the phone');
    ok(p.els.detail.focused > 0, 'the focus goes to the job');
    if (phone) { p.escape(); eq(p.els.work.className, 'work', 'Escape goes back to the list'); }
  }
});

// ---- another repository ------------------------------------------------------------

/* Two repositories that both have a job 109, with another title. */
const TWO = { result: 'ok', reason: null, repositories: [DEMO.repository, 'contoso/other'] };
function other() {
  const e = JSON.parse(JSON.stringify(DEMO));
  e.repository = 'contoso/other';
  e.jobs.find(j => j.issue === 109).title = 'APP-99: the job of the other repository';
  return e;
}
const switchTo = (readRepository, kind) => app.showRepository({ kind: kind || 'snapshot', readRepository }, TWO, 'contoso/other');

test('another repository starts with its own first row, also when it has a job with the same number', async () => {
  const p = setup(false);
  p.click(pick(109));
  p.click({ 'data-a': 'details' });
  await switchTo(async () => ({ result: 'ok', reason: null, repository: other() }));
  eq(global.ui.sel.jobs === '109', false, 'the number of the old job is no selection now');
  ok(!p.els.detail.innerHTML.includes('<span>Job 109</span>') && p.els.detail.innerHTML.includes('>Show details<'), 'the first row, in its simple view');
  p.click(pick(109));
  ok(p.els.detail.innerHTML.includes('the job of the other repository'), 'job 109 is the one of the other repository');
});

test('while another repository is read, no job of the old one stays on the page', async () => {
  for (const [kind, words] of [['snapshot', 'The app reads the repository'], ['server', 'Start-SfApp reads GitHub']]) {
    const p = setup(false);
    p.click(pick(109));
    let end = null;
    const read = switchTo(() => new Promise(r => { end = r; }), kind);
    ok(p.els.detail.innerHTML.includes(words) && p.els.detail.innerHTML.includes('class="readbox"'), kind + ': the words of a read that runs');
    const all = ['nav', 'bands', 'rows', 'foot', 'detail'].map(id => p.els[id].innerHTML).join('');
    ok(!/data-a="pick"|Not known|Job 109/.test(all), kind + ': no old job, and nothing is Not known yet');
    ok(p.els.tools.innerHTML.includes('contoso/other'), 'the new repository');
    p.type('export');
    ok(p.els.rows.innerHTML.includes(global.SEARCH_WORDS.reading), 'the search says that the read runs');
    p.type('');
    p.click({ 'data-a': 'nav', 'data-s': 'history' });
    ok(/aria-current="page">History</.test(p.els.nav.innerHTML) && p.els.detail.innerHTML.includes('class="readbox"'), 'another page keeps the words, and the top bar follows');
    end({ result: 'ok', reason: null, repository: other() });
    await read;
    ok(p.els.rows.innerHTML.includes('Activity') && !p.els.detail.innerHTML.includes('class="readbox"'), 'then the page of the new repository');
  }
});

test('a read of another repository that stops with an error says Not known, never a read that runs for ever', async () => {
  const p = setup(false);
  await switchTo(async () => { throw new Error('planted'); });
  ok(p.els.detail.innerHTML.includes('Not known') && p.els.detail.innerHTML.includes(global.REFRESH.stopped), 'Not known, with why');
  ok(!p.els.detail.innerHTML.includes('class="readbox"'), 'no read runs');
});

test('the answer of an older choice never shows under the newer repository', async () => {
  const p = setup(false), ends = [];
  const read = () => new Promise(r => { ends.push(r); });
  const first = switchTo(read), second = app.showRepository({ kind: 'snapshot', readRepository: read }, TWO, DEMO.repository);
  ends[0]({ result: 'ok', reason: null, repository: other() });
  await first;
  ok(p.els.detail.innerHTML.includes('class="readbox"') && global.ui.entry === null, 'the newer read still runs');
  ends[1]({ result: 'ok', reason: null, repository: JSON.parse(JSON.stringify(DEMO)) });
  await second;
  eq(global.ui.entry.repository, DEMO.repository, 'the newer choice');
});

test('Read again starts one read, and says why when the last one is new', () => {
  let reads = 0;
  const server = readAt => {
    const p = setup(false, { source: { kind: 'server' }, served: true, session: { ok: true, token: 'a1'.repeat(32) } });
    global.ui.entry.readAt = new Date(readAt).toISOString();
    global.ui.source = { kind: 'server' };
    global.openServerSource = () => { reads++; return new Promise(() => { }); };
    return p;
  };
  let p = server(Date.now() - 10000);
  p.click({ 'data-a': 'read' });
  eq(reads, 0, 'a read 10 seconds old');
  ok(p.els.toasthost.innerHTML.includes('less than 30 seconds ago'), 'the message says why');
  p = server(Date.now() - 60000);
  p.click({ 'data-a': 'read' });
  p.click({ 'data-a': 'read' });
  eq(reads, 1, 'a read 60 seconds old: one read, also for two clicks');
});

run('app pages');
