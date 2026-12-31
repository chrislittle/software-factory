/* SF-APP-1: the plain-English gate for the app's visible text (CLAUDE.md
 * hard rule 9, the owner-words skill).
 *
 * The text is the page's own text nodes and the words a person reads in an
 * attribute (aria-label, title, placeholder), from the static page AND from
 * every page the app paints, painted with the app-snapshot sample, a failed
 * read and the live source. A second pass reads EVERY string literal of the
 * page's script and of src/app/external/data.js (tests/js/_literals.js), so a
 * sentence that no painted page shows is read too. The checks:
 * - no rejected word and no target product word, from the one list in
 *   tests/fixtures/factory-words.json that tests/unit/FactoryWords.Tests.ps1
 *   reads too (one rule, one fixture);
 * - the sentence rules of tests/fixtures/sentence-rules.json, which
 *   tests/unit/ModuleWords.Tests.ps1 reads too: at most 25 words in a
 *   description and 20 in an instruction, no passive voice, no -ing word.
 *   A sentence is an instruction when it starts with a verb of the fixture's
 *   list. Each sentence of a button or a link is an instruction too.
 *
 * WHAT THIS CANNOT CATCH: an instruction whose verb is not in the list and is
 * not on a button or a link; a passive with no form of be ("the file changed by
 * the builder"); an irregular participle that is not in the fixture's list; a
 * participle that a ternary or a call gives (the gate sees a value there); an
 * instruction after a condition with commas that start no new part, after "You
 * must" or "Please", or that starts with a name of the fixture ("Open issues
 * ..."); a passive with a contraction ("It's refused.") or with a participle
 * after a dash ("self-approved"); a sentence that the page joins from parts that are not one sum
 * of strings and that no painted page shows; and an invented word that is
 * not in the list. The title of an issue or a pull request is the target's
 * text, so only the refused words are checked in it. The reasons that the module writes have their own gate,
 * tests/unit/ModuleWords.Tests.ps1. No gate reads the words of GitHub's own
 * answers, or of a model.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { literalTexts, VALUE } = require('./_literals');
const { liftPage, liftConst, modelOf, source, test, eq, ok, run, REPO } = Object.assign({}, require('./_harness'), {
  source: file => fs.readFileSync(path.join(REPO, file), 'utf8').replace(/\r\n/g, '\n'),
});

const PAGE = 'src/app/index.html';
const SAMPLE = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-snapshot.json'), 'utf8'));
const WORDS = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/factory-words.json'), 'utf8'));
const RULES = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/sentence-rules.json'), 'utf8'));

// SF-APP-MOCKUP-1: every function and table of the page, in one scope.
const app = liftPage(PAGE).app;
const REGISTRY = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/work-types.json'), 'utf8'));
const SETTINGS = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/target-settings.json'), 'utf8'));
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
function wordCount(sentence) { return sentence.split(/\s+/).filter(w => /[A-Za-z0-9]/.test(w) || w.includes(VALUE)).length; }

const INSTRUCTION = new RegExp(RULES.instruction.leadIn + '(?!(?:' + RULES.instruction.names.join('|') + ')\\b)(?:' + RULES.instruction.verbs.join('|') + ')(?![\\w-])', 'i');
const PASSIVE = new RegExp('\\b(' + RULES.passive.be + ')((?:\\s+(?:' + RULES.passive.adverb + ')){0,3})\\s+(' + RULES.passive.participle + ')\\b(\\s+by\\b)?', 'gi');
const ING = new RegExp(RULES.ing.pattern, 'gi');

/* Every sentence rule that one text breaks: { kind, text }. control true: the
 * text is on a button or a link, so each sentence is an instruction. */
function sentenceProblems(text, control) {
  const found = [];
  for (const s of sentences(text)) {
    const n = wordCount(s);
    const kind = control || INSTRUCTION.test(s) ? 'instruction' : 'description';
    if (n > RULES.maxWords[kind]) { found.push({ kind, text: `${n} words in "${s}"` }); }
  }
  for (const m of text.matchAll(PASSIVE)) {
    const state = RULES.passive.states.some(e => e.word === m[3].toLowerCase());
    if (state && /^(?:is|are)$/i.test(m[1]) && !m[4]) { continue; }
    found.push({ kind: 'passive', text: `passive "${m[0]}" in "${text}"` });
  }
  for (const m of text.matchAll(ING)) {
    const word = m[0].toLowerCase();
    if (RULES.ing.exceptions.some(e => e.word === word && (!e.whole || text.trim().toLowerCase() === word))) { continue; }
    found.push({ kind: 'ing', text: `-ing word "${m[0]}" in "${text}"` });
  }
  return found;
}

/* Every problem with the words of these segments, one string each. */
function wordProblems(segs, control) {
  const found = [];
  for (const seg of segs) {
    for (const b of banned) { if (b.re.test(seg)) { found.push(`${b.kind} in "${seg}"`); } }
    for (const p of sentenceProblems(seg, control)) { found.push(p.text); }
  }
  return found;
}

/* The segments of each button and each link in a piece of HTML. */
function controlSegments(html) {
  return [...html.replace(/<!--[\s\S]*?-->/g, '\n').matchAll(/<(button|a)\b[^>]*>[\s\S]*?<\/\1>/gi)].flatMap(m => segments(m[0]));
}

/* The segments of every string literal of one script. A literal is often a
 * piece of HTML that starts or ends inside a tag: that part of the tag is no
 * text, and the words of its attributes are read before it goes. A literal
 * with no space that starts with a lower-case letter or a sign is a key, a
 * class or a path, and a text with no word of three letters is the drawing of
 * an icon: neither is a word a person reads. */
function literalSegments(js) {
  const texts = literalTexts(js);
  const segs = [];
  for (const { text } of texts) {
    segs.push(...segments(text.replace(/<[^>]*>|^[^<>]*"[^<>]*>|<[^<>]*$/g, tag => {
      const words = [...tag.matchAll(/\b(?:aria-label|title|placeholder)="([^"]*)/g)].map(m => m[1]);
      return '\n' + words.join('\n') + '\n';
    })).filter(s => /[A-Za-z]{3}|^[A-Z][a-z]\b/.test(s) && (/\s/.test(s) || /^[A-Z]/.test(s))));
  }
  return { segs, literals: texts.reduce((n, t) => n + t.literals, 0) };
}

/* The script of the page: everything in its <script> elements. */
function pageScript() {
  return [...source(PAGE).matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi)].map(m => m[1]).join('\n');
}

/* The sample entries, plus the first one with the registry and settings
 * samples in it, so Settings paints its parts too. */
function entries() {
  const full = JSON.parse(JSON.stringify(SAMPLE.repositories[0]));
  full.reads.registry = { result: 'ok', readAt: '2026-11-28T12:00:07Z', reason: null };
  full.registry = { result: 'ok', document: REGISTRY, reason: null };
  full.settings = { result: 'ok', document: SETTINGS, reason: null };
  // A closed issue that kept live labels: its History row and its job view.
  full.jobs.push({ issue: 90, title: 'A closed job ticket', link: 'https://github.com/contoso/target/issues/90', open: false,
    labels: ['factory:building', 'factory:needs-owner', 'worker:claude-code-pc-builder', 'round:2'], updatedAt: '2026-11-28T06:00:00Z',
    status: { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null } });
  return SAMPLE.repositories.concat([full]);
}

/* One page as the browser shows it: the top bar, the bands, the list with its
 * foot, and what is selected. */
function pageOf(place, sel, m) {
  return app.bandsHTML(m) + app.navHTML(place, m.board.known ? m.lists.actions.length : null) + app.toolsHTML(m) + app.listHTML(app.groupsOf(place, m), sel, 3) + app.footHTML(m) + app.detailHTML(place, sel, m);
}

/* Every page of the app, painted (SF-APP-DESIGN-A-1): each row of the five
 * pages, with and without its details, each line of What happened open, each
 * work type open, a pause that is on, a newest read that failed, and the
 * search. */
function paintedHTML() {
  const html = [source(PAGE)];
  for (const entry of entries()) {
    const board = app.boardOf(entry), base = { sourceKind: 'server', readsAgain: true };
    for (const details of [false, true]) {
      const m = modelOf(app, entry, Object.assign({ details }, base));
      for (const p of global.PLACES) {
        html.push(pageOf(p.key, null, m));
        for (const r of app.groupsOf(p.key, m).flatMap(g => g.rows)) { html.push(app.detailHTML(p.key, r.id, m)); }
      }
    }
    for (const v of board.jobs) {
      for (const e of app.historyOf(v, entry, 0)) { html.push(app.jobPage(v, modelOf(app, entry, Object.assign({ event: [app.eventKey(e)] }, base)))); }
      html.push(app.jobPage(v, modelOf(app, entry, Object.assign({ copyFailed: String(v.issue) }, base))));
    }
    for (const g of app.workTypeRows(entry, board).groups) { for (const r of g.rows) { html.push(app.detailHTML('settings', 'work-types', modelOf(app, entry, Object.assign({ type: r.key }, base)))); } }
    html.push(pageOf('jobs', null, modelOf(app, entry, Object.assign({ paused: true, pausedAt: entry.readAt, failed: 'GitHub answered HTTP 502.' }, base))));
    html.push(app.searchHTML(app.searchJobs(board, 'the'), 'the'));
    html.push(app.searchHTML([], 'zzz'));
    // SF-APP-SEARCH-NOT-KNOWN-1: with the reads that failed, and with a pull request only.
    for (const x of [entry, null, Object.assign({}, entry, { jobs: null }), Object.assign({}, entry, { pullRequests: null })]) {
      const b = app.boardOf(x);
      for (const q of ['#5', 'zzz']) { html.push(app.searchHTML(app.searchJobs(b, q), q, false, false, app.searchFacts(b, x, q))); }
    }
  }
  html.push(app.toastHTML('The pause: Not known.'));
  const connections = (sourceKind, list, entry) => html.push(app.detailHTML('settings', 'connections', modelOf(app, entry, { sourceKind, list })));
  // No file beside the page, and a file that the app cannot read.
  for (const fileWhy of [null, 'The file is not valid JSON.']) { html.push(app.startAppHTML({ fileWhy })); }
  for (const p of global.PLACES) { html.push(pageOf(p.key, null, modelOf(app, null))); }
  const list = { result: 'ok', reason: null, repositories: SAMPLE.repositories.map(r => r.repository) };
  html.push(app.partHTML('picker', app.pickerBody({ list, chosen: 'contoso/target' })));
  // The page that Start-SfApp serves (SF-APP-LOCAL-1).
  connections('server', null, SAMPLE.repositories[0]);
  for (const why of [global.SERVER.noAnswer, global.SERVER.noSession, global.SERVER.launchRefused, global.SERVER.noStore]) {
    connections('server', { result: 'not-known', reason: why, repositories: [] }, null);
  }
  html.push(app.toolsHTML(modelOf(app, SAMPLE.repositories[0], { list })));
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
    connections('server', { result: 'not-known', reason: why, repositories: [] }, null);
  }
  return html;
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
  const max = RULES.maxWords.description;
  const long = Array.from({ length: max + 1 }, (_, i) => 'word' + i).join(' ') + '.';
  eq(wordProblems([long]).length, 1, 'a sentence of 26 words');
  const limit = Array.from({ length: max }, (_, i) => 'word' + i).join(' ') + '. · · ·';
  eq(wordProblems([limit]), [], 'a sentence of 25 words, and marks that are not words');
});

test('the segments come from text nodes and the attributes a person reads', () => {
  eq(segments('<p title="A tip.">One. <b>Two</b></p><script>const x = "belt";</script><!-- note -->'), ['A tip.', 'One.', 'Two'], 'segments');
});

test('each case of the sentence rules gives its own problems', () => {
  ok(RULES.cases.length >= 20, 'the fixture has its cases');
  for (const c of RULES.cases) { eq(sentenceProblems(c.text).map(p => p.kind).sort(), c.kinds.slice().sort(), `${c.why}: "${c.text}"`); }
  eq([...new Set(RULES.cases.flatMap(c => c.kinds))].sort(), ['description', 'ing', 'instruction', 'passive'], 'a case for each kind');
});

test('a planted instruction of 21 words, a planted passive and a planted -ing noun are each one problem', () => {
  const words = n => Array.from({ length: n }, (_, i) => 'word' + i).join(' ');
  eq(wordProblems(['Open ' + words(20) + '.']).length, 1, 'an instruction of 21 words');
  eq(wordProblems(['Open ' + words(19) + '.']), [], 'an instruction of 20 words');
  eq(wordProblems(['The coordinator closed the issue, and the label was removed.']).length, 1, 'a passive');
  eq(wordProblems(['The testing of the branch starts.']).length, 1, 'an -ing noun');
});

test('each sentence of a button and of a link is an instruction', () => {
  const text = Array.from({ length: 21 }, (_, i) => 'word' + i).join(' ');
  for (const html of [`<p>${text}</p><button type="button" data-a="x"><b>${text}</b></button>`, `<p>${text}</p><a href="#">${text}</a>`]) {
    eq(wordProblems(segments(html)), [], 'a description of 21 words');
    eq(wordProblems(controlSegments(html), true).length, 1, 'the same words on a control');
  }
});

test('the scan of the literals finds a planted sentence that no page paints', () => {
  const bad = 'The label was removed.';
  const planted = [
    [`const x = '${bad}';`, 'single quotes'],
    [`const x = "${bad}";`, 'double quotes'],
    [`const x = \`${bad}\`;`, 'a template literal'],
    ["const x = 'The label ' + name + ' was removed.';", 'a value in the sentence'],
    ["const x = 'The label was ' + 'removed.';", 'two literals'],
    ["const x = a + f(b, [1, 2]) + 'The label was removed.';", 'a literal after values'],
    ["const x = 'Now: ' + (y ? 'The label was removed.' : '') + '.';", 'a literal inside a value'],
    ['const x = `Now: ${y ? "The label was removed." : ""}.`;', 'a literal inside a template literal'],
    ['const x = `The label ${name} was removed.`;', 'a value in a template literal'],
    [`const re = /["'\`]/g; const x = '${bad}';`, 'after a regular expression with quote marks'],
    [`const re = /[/"]/; const x = '${bad}';`, 'after a regular expression with a slash and a quote mark in a class'],
    [`/* it's */ const y = 4 / 2; // don't\nconst x = '${bad}';`, 'after comments and a division'],
    [`const x = '<p class="note">${bad}</p>';`, 'HTML'],
    [`const x = '" class="note">${bad}<b class="';`, 'HTML that starts and ends inside a tag'],
    [`const x = '<p title="${bad}">';`, 'an attribute'],
  ];
  for (const [js, what] of planted) { eq(wordProblems(literalSegments(js).segs).length, 1, what); }
  eq(literalSegments(`const x = '" class="note">${bad}<b class="';`).segs, [bad], 'the parts of a tag are no text');
  const near = n => `const x = 'The ${'word '.repeat(n)}' + name + '.';`;
  eq([wordProblems(literalSegments(near(23)).segs).length, wordProblems(literalSegments(near(24)).segs).length], [0, 1], 'a value is one word of a sentence');
  eq(literalSegments("// 'The label was removed.'\n/* 'It was removed.' */ const x = /a 'was removed' b/;").segs, [], 'a comment and a regular expression are not text');
  eq(literalSegments("f('loading', 'data-b', 'Waiting'); const s = 'It\\'s \\u0041.';").segs, ['Waiting', "It's A."], 'a key is no text, and an escape is its character');
});

test('the scan of the literals stops when it loses its place', () => {
  for (const js of ["const x = 'no end;\nf();", 'const x = `no end;', '/* no end', 'const x = `${ no end`;']) {
    let message = '';
    try { literalTexts(js); } catch (e) { message = e.message; }
    ok(/with no end at line 1/.test(message), `${JSON.stringify(js)} stops the scan`);
  }
});

test('every string literal of the page\'s script and of the data interface follows the word rules', () => {
  // Today 2789 and 114 literals. Far fewer means that the scan lost its place.
  for (const [name, js, least, known] of [
    ['the page', pageScript(), 2300, ['To sort', 'Choose a repository', 'The page stopped with an error before it showed what it read. Reload the page.']],
    ['data.js', source('src/app/external/data.js'), 90, [global.READ_LIMIT.file, global.SERVER.noAnswer]],
  ]) {
    const { segs, literals } = literalSegments(js);
    ok(literals >= least, `${name}: the scan read ${literals} literals, and the least is ${least}`);
    for (const k of known) { ok(segs.includes(k), `${name}: the scan read "${k}"`); }
    eq(wordProblems(segs), [], name);
  }
});

// SF-APP-DESIGN-A-1, the owner's decision of 2026-12-31: "what is this source?
// I don't get it." No text of the page or of a read says "snapshot" or
// "Source:". The one exception is the button that opens such a file.
test('no text of the page says snapshot or Source, but the button that opens such a file', () => {
  const bad = s => /snapshot|\bSource:/i.test(s) && !/^[A-Z_]+$/.test(s); // the name of a global is no text
  eq(['Source: Snapshot file.', 'The snapshot does not say it.', 'Trusted sources'].map(bad), [true, true, false], 'the check finds a planted one');
  const segs = literalSegments(pageScript()).segs.concat(literalSegments(source('src/app/external/data.js')).segs, paintedHTML().flatMap(segments));
  const button = 'Open a snapshot file';
  ok(segs.includes(button), 'the button');
  eq([...new Set(segs.filter(s => s !== button && bad(s)))], [], 'texts with the word');
});

test('the app\'s visible text follows the word rules', () => {
  const html = paintedHTML();
  const all = html.flatMap(segments);
  // The title of an issue or of a pull request is text of the target: a person
  // there writes it, and the page shows it as it is. The sentence rules do not
  // hold for it; the refused words do.
  const titles = new Set(SAMPLE.repositories.flatMap(r => (r.jobs || []).concat(r.pullRequests || [])).map(x => x.title));
  ok(titles.size > 5 && all.some(s => titles.has(s)), 'the painted pages show titles');
  eq([...titles].flatMap(t => banned.filter(b => b.re.test(t))), [], 'no refused word in a title');
  const segs = all.filter(s => !titles.has(s));
  const controls = html.flatMap(controlSegments).filter(s => !titles.has(s));
  ok(segs.length > 100, `the gate read the page (${segs.length} segments)`);
  ok(segs.includes('Your actions'), 'the painted pages are in the text');
  ok(segs.includes('Claude Code builder on the PC'), 'Settings painted the registry');
  ok(segs.includes('Model asked for'), 'the details of a job are in the text');
  ok(segs.includes('Start-SfApp reads GitHub'), 'the first view is in the text');
  ok(segs.includes(global.SEARCH_WORDS.reading), 'the search while the first read runs is in the text');
  ok(segs.includes('Job tickets: Not known'), 'the search after a failed read is in the text');
  ok(segs.some(s => s.includes(global.READ_LIMIT.file)), 'the reasons of a read past its time limit are in the text');
  ok(controls.length > 100 && controls.includes('Show details'), `the gate read the buttons and the links (${controls.length} segments)`);
  eq([...new Set(wordProblems(segs))], [], 'problems');
  eq([...new Set(wordProblems(controls, true))], [], 'problems on a button or a link');
});

run('app words');
