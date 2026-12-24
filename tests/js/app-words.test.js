/* SF-APP-1: the plain-English gate for the app's visible text (CLAUDE.md
 * hard rule 9, the owner-words skill).
 *
 * The text is the page's own text nodes and the words a person reads in an
 * attribute (aria-label, title, placeholder), from the static page AND from
 * every screen the app paints, painted with the app-snapshot sample, a failed
 * read and the live source. The checks:
 * - no rejected word and no target product word, from the one list in
 *   tests/fixtures/factory-words.json that tests/unit/FactoryWords.Tests.ps1
 *   reads too (one rule, one fixture);
 * - no sentence longer than 25 words (a description; ASD-STE100 rule 5).
 *
 * WHAT THIS CANNOT CATCH: the 20-word limit of an instruction (the gate cannot
 * tell an instruction from a description), passive voice, -ing nouns and an
 * invented word that is not in the list. SF-APP-WORDS-1 holds those.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, liftConst, source, test, eq, ok, run, REPO } = Object.assign({}, require('./_harness'), {
  source: file => fs.readFileSync(path.join(REPO, file), 'utf8').replace(/\r\n/g, '\n'),
});

const PAGE = 'src/app/index.html';
const SAMPLE = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-snapshot.json'), 'utf8'));
const WORDS = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/factory-words.json'), 'utf8'));
const MAX_WORDS = 25;

// SF-APP-MOCKUP-1: every function and table of the page, in one scope.
const app = liftPage(PAGE).app;
const REGISTRY = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/work-types.json'), 'utf8'));
const SETTINGS = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/target-settings.json'), 'utf8'));
global.LIVE = liftConst('src/app/external/data.js', 'LIVE');
global.SERVER = liftConst('src/app/external/data.js', 'SERVER');
global.READ_LIMIT = liftConst('src/app/external/data.js', 'READ_LIMIT');
// The answers Start-SfApp writes (SF-APP-LOCAL-1): the samples, and the
// sentences of Invoke-SfAppOwnerAction, which the page shows as they are.
const ANSWERS = ['app-action-answer.json', 'app-action-answer.refused.json']
  .map(f => JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples', f), 'utf8')));

const rx = w => new RegExp(w.pattern, w.caseSensitive ? '' : 'i');
const banned = WORDS.productWords.map(w => ({ kind: 'product word', re: rx(w) }))
  .concat(WORDS.rejectedWords.map(w => ({ kind: 'rejected word', re: rx(w) })));

/* The words a person reads in one piece of HTML, one segment per text node or
 * attribute. Script, style and comments are not read. */
function segments(html) {
  const out = [];
  const body = html.replace(/<script[\s\S]*?<\/script>/gi, '\n').replace(/<style[\s\S]*?<\/style>/gi, '\n').replace(/<!--[\s\S]*?-->/g, '\n');
  for (const m of body.matchAll(/\b(?:aria-label|title|placeholder)="([^"]*)"/g)) { out.push(m[1]); }
  for (const part of body.replace(/<[^>]*>/g, '\n').split('\n')) { out.push(part); }
  return out.map(s => s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;/g, "'")
    .replace(/&middot;/g, '·').replace(/&amp;/g, '&').replace(/\s+/g, ' ').trim()).filter(Boolean);
}

function sentences(text) { return text.split(/(?<=[.!?])\s+/).filter(Boolean); }
function wordCount(sentence) { return sentence.split(/\s+/).filter(w => /[A-Za-z0-9]/.test(w)).length; }

/* Every problem with the words of these segments, one string each. */
function wordProblems(segs) {
  const found = [];
  for (const seg of segs) {
    for (const b of banned) { if (b.re.test(seg)) { found.push(`${b.kind} in "${seg}"`); } }
    for (const s of sentences(seg)) {
      const n = wordCount(s);
      if (n > MAX_WORDS) { found.push(`${n} words in "${s}"`); }
    }
  }
  return found;
}

/* The sample entries, plus the first one with the registry and settings
 * samples in it, so the Set up screens paint their tables too. */
function entries() {
  const full = JSON.parse(JSON.stringify(SAMPLE.repositories[0]));
  full.reads.registry = { result: 'ok', readAt: '2026-11-28T12:00:07Z', reason: null };
  full.registry = { result: 'ok', document: REGISTRY, reason: null };
  full.settings = { result: 'ok', document: SETTINGS, reason: null };
  // A closed issue that kept live labels: its History row and panel words.
  full.jobs.push({ issue: 90, title: 'A closed job ticket', link: 'https://github.com/contoso/target/issues/90', open: false,
    labels: ['factory:building', 'factory:needs-owner', 'worker:claude-code-pc-builder', 'round:2'], updatedAt: '2026-11-28T06:00:00Z',
    status: { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null } });
  return SAMPLE.repositories.concat([full]);
}

/* Every screen of the app, painted (SF-APP-MOCKUP-1: each screen of the rail,
 * both arrangements of the Live view, the narrow tabs, the job and work type
 * panels and the search). */
function paintedText() {
  const html = [source(PAGE)];
  const now = Date.parse('2026-11-28T12:30:00Z');
  for (const entry of entries()) {
    const board = app.boardOf(entry);
    const lists = { known: board.known, actions: board.known ? app.actionsOf(board) : [], problems: app.problemsOf(board, entry), activity: board.known ? app.activityOf(entry) : [] };
    html.push(app.liveHTML(board));
    for (const tab of ['actions', 'problems', 'activity']) { html.push(app.panelHTML(lists, tab)); }
    html.push(app.barHTML({ repository: entry.repository, actions: lists.actions.length, problems: lists.problems.length, readAt: entry.readAt, inWork: app.versionFacts(entry).inWork, coordinator: 'Not known' }));
    html.push(app.navHTML('live', app.navCounts(board, entry)));
    for (const s of global.SCREENS.filter(x => x.key)) {
      for (const [arrange, wide, tab] of [['stage', true, 'actions'], ['place', true, 'problems'], ['stage', false, 'flow'], ['stage', false, 'activity']]) {
        if (s.key !== 'live' && arrange === 'place') { continue; }
        html.push(app.screenHTML(s.key, { entry, board, lists, sourceKind: 'server', list: null, now, filter: { workType: 'all', show: 'all', q: '' }, arrange, tab, wide,
          tables: { backlog: { tab: 'all', sort: 'issue', dir: -1, page: 0, per: 25, q: '' }, history: { sort: 'issue', dir: -1, page: 0, per: 25, q: '' } } }));
      }
    }
    for (const v of board.jobs) {
      for (const tab of ['overview', 'issue', 'file']) { html.push(app.drawerHTML('job', v.title, 'Job ticket #' + v.issue, app.jobDrawerBody(v, entry, tab))); }
    }
    for (const g of app.workTypeRows(entry, board).groups) { for (const r of g.rows) { html.push(app.drawerHTML('type', r.name, 'Work type', app.typeDrawerBody(r))); } }
    html.push(app.searchHTML(app.searchJobs(board, 'the'), 'the'));
    html.push(app.searchHTML([], 'zzz'));
    // SF-APP-SEARCH-NOT-KNOWN-1: with the reads that failed, and with a pull request only.
    for (const x of [entry, null, Object.assign({}, entry, { jobs: null }), Object.assign({}, entry, { pullRequests: null })]) {
      const b = app.boardOf(x);
      for (const q of ['#5', 'zzz']) { html.push(app.searchHTML(app.searchJobs(b, q), q, false, false, app.searchFacts(b, x, q))); }
    }
  }
  html.push(app.toastHTML('The pause: Not known.'));
  const empty = { actions: [], problems: [], activity: [] };
  for (const tab of ['actions', 'problems', 'activity']) { html.push(app.panelHTML(empty, tab)); }
  html.push(app.barHTML({ repository: null, actions: 0, problems: 0, readAt: null }));
  const live = { result: 'not-known', reason: global.LIVE.reason, repositories: [] };
  html.push(app.connectionsBody(app.connectionsOf('live', live, null, Date.now())));
  html.push(app.liveHTML(app.boardOf(null)));
  const list = { result: 'ok', reason: null, repositories: SAMPLE.repositories.map(r => r.repository) };
  html.push(app.partHTML('picker', app.pickerBody({ sourceKind: 'snapshot', list, chosen: 'contoso/target' })));
  html.push(app.partHTML('picker', app.pickerBody({ sourceKind: 'live', list: live, chosen: null })));
  // The page that Start-SfApp serves (SF-APP-LOCAL-1).
  const entry = SAMPLE.repositories[0];
  html.push(app.barHTML({ repository: entry.repository, actions: 0, problems: 0, readAt: entry.readAt, sourceKind: 'server' }));
  html.push(app.connectionsBody(app.connectionsOf('server', null, entry, Date.parse('2026-11-28T12:30:00Z'))));
  for (const why of [global.SERVER.noAnswer, global.SERVER.noSession, global.SERVER.launchRefused, global.SERVER.noStore]) {
    html.push(app.connectionsBody(app.connectionsOf('server', { result: 'not-known', reason: why, repositories: [] }, null, Date.now())));
  }
  html.push(app.partHTML('picker', app.pickerBody({ sourceKind: 'server', list, chosen: null, serverOffered: true })));
  html.push(app.partHTML('pause', app.pauseBody({ state: 'choose', answer: null }), false));
  html.push(app.partHTML('pause', app.pauseBody({ state: 'sending', answer: null }), true));
  for (const a of ANSWERS) { html.push(app.partHTML('pause', app.pauseBody({ state: 'answer', answer: a }), true)); }
  html.push(app.partHTML('pause', app.pauseBody({ state: 'answer', answer: { result: 'not-known', paused: null, lines: [global.SERVER.actionNoAnswer] } }), true));
  // SF-APP-FIRST-LOAD-1: the first view of each source, the page that
  // stopped, and the reasons of a read past its time limit.
  for (const kind of ['server', 'snapshot', 'demo']) { html.push(app.firstViewHTML(kind)); }
  html.push(app.nkYet('Not known', global.FIRST_VIEW.stopped));
  html.push(app.searchHTML([], 'build', false, true));
  for (const why of [global.READ_LIMIT.server, global.READ_LIMIT.file]) {
    html.push(app.connectionsBody(app.connectionsOf('server', { result: 'not-known', reason: why, repositories: [] }, null, Date.now())));
  }
  return html.flatMap(segments);
}

test('the matcher catches each planted word', () => {
  const planted = [
    'Schema ' + 'migr' + 'ations', 'a virtual ' + 'machine', 'the V' + 'Ms', 'two di' + 'sks', 'the guest ' + 'script runs',
    'the hyper' + 'visor host', 'wa' + 've 1', 'Lift ' + 'and shift', 'the l' + 'ab test', 'what the opera' + 'tor sees',
    'a custo' + 'mer\'s machine',
    'the conveyor ' + 'belt', 'Your ' + 'inbox', 'the ' + 'numbers', 'GitHub ' + 'cloud', 'Delivery ' + 'Desk',
  ];
  eq(planted.length, WORDS.productWords.length + WORDS.rejectedWords.length, 'one planted text for each entry of the list');
  planted.forEach((text, i) => {
    eq(banned[i].re.test(text), true, `entry ${i} catches "${text}"`);
    eq(wordProblems([text]).length, 1, `"${text}" is one problem`);
  });
});

test('the matcher leaves ordinary words alone', () => {
  eq(wordProblems(['A label, the number of jobs, VMSS, a beltway? schema v1 -> vM. Waits for the owner.']), [], 'ordinary words');
});

test('the matcher catches a long sentence, and counts words, not marks', () => {
  const long = Array.from({ length: MAX_WORDS + 1 }, (_, i) => 'word' + i).join(' ') + '.';
  eq(wordProblems([long]).length, 1, 'a sentence of 26 words');
  const limit = Array.from({ length: MAX_WORDS }, (_, i) => 'word' + i).join(' ') + '. · · ·';
  eq(wordProblems([limit]), [], 'a sentence of 25 words, and marks that are not words');
});

test('the segments come from text nodes and the attributes a person reads', () => {
  eq(segments('<p title="A tip.">One. <b>Two</b></p><script>const x = "belt";</script><!-- note -->'), ['A tip.', 'One.', 'Two'], 'segments');
});

test('the app\'s visible text has no rejected word, no product word and no long sentence', () => {
  const segs = paintedText();
  ok(segs.length > 100, `the gate read the page (${segs.length} segments)`);
  ok(segs.includes('Waits for the owner'), 'the painted screens are in the text');
  ok(segs.includes('Claude Code builder on the PC'), 'the Set up screens painted the registry');
  ok(segs.includes('Checks before the merge'), 'the job panel is in the text');
  ok(segs.includes('Start-SfApp reads GitHub'), 'the first view is in the text');
  ok(segs.includes(global.SEARCH_WORDS.reading), 'the search while the first read runs is in the text');
  ok(segs.includes('Job tickets: Not known'), 'the search after a failed read is in the text');
  ok(segs.some(s => s.includes(global.READ_LIMIT.file)), 'the reasons of a read past its time limit are in the text');
  eq(wordProblems(segs), [], 'problems');
});

run('app words');
