/* SF-JOB-FACTS-1: Settings, Rules shows each complexity of a job
 * (design section 4, The job facts; section 7, How the coordinator routes a
 * job): its definition and where a builder of it may run, from the setting
 * complexity of the settings file. A settings file of version 4 has no such
 * setting: the defaults of the schema apply, and the page says so. A value
 * the app cannot read is Not known, never a default (CLAUDE.md hard rule 13).
 *
 * The page's own functions run with the settings and registry samples, as
 * the snapshot carries them. The defaults of the page are held to the
 * defaults of schemas/target-settings.schema.json, so the two cannot drift.
 * canDo has no size now: a registry of version 2 that still lists one shows
 * no size word (the module's reader takes them out the same way).
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, modelOf, test, eq, ok, run, REPO } = require('./_harness');

const PAGE = 'src/app/index.html';
const SAMPLE = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/app-snapshot.json'), 'utf8'));
const REGISTRY = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/work-types.json'), 'utf8'));
const SETTINGS = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/samples/target-settings.json'), 'utf8'));
const SCHEMA = JSON.parse(fs.readFileSync(path.join(REPO, 'schemas/target-settings.schema.json'), 'utf8'));

const lifted = liftPage(PAGE);
const app = lifted.app;
for (const c of ['COMPLEXITY_DEFAULTS', 'RUNS_ON_WORDS', 'CAN_DO_WORDS', 'RISKY_JOB_PLACES']) {
  if (!lifted.consts.includes(c)) { throw new Error('the page has no table ' + c); }
}

/* The sample's first repository, with the given settings document and the
 * registry sample, both read as the reader would leave them. */
function repo(settings, registry) {
  const e = JSON.parse(JSON.stringify(SAMPLE.repositories[0]));
  e.reads.settings = { result: 'ok', readAt: '2026-12-05T12:00:06Z', reason: null };
  e.settings = { result: 'ok', document: JSON.parse(JSON.stringify(settings)), reason: null };
  e.reads.registry = { result: 'ok', readAt: '2026-12-05T12:00:07Z', reason: null };
  e.registry = { result: 'ok', document: JSON.parse(JSON.stringify(registry || REGISTRY)), reason: null };
  return e;
}
const rules = entry => app.detailHTML('settings', 'rules', modelOf(app, entry));
const byKey = rows => Object.fromEntries(rows.map(r => [r.key, r]));
const SCHEMA_RULES = SCHEMA.properties.complexity.properties;

test('the defaults of the page are the defaults of the settings schema', () => {
  for (const k of ['simple', 'complex']) {
    eq(global.COMPLEXITY_DEFAULTS[k].definition, SCHEMA_RULES[k].properties.definition.default, k + ' definition');
    eq(global.COMPLEXITY_DEFAULTS[k].runsOn, SCHEMA_RULES[k].properties.runsOn.default, k + ' places');
  }
  eq(Object.keys(global.COMPLEXITY_DEFAULTS).sort(), ['complex', 'simple'], 'two complexities, no more');
});

test('each complexity shows its definition and its places from the settings file', () => {
  const r = app.complexityRows(repo(SETTINGS));
  eq(r.known, true, 'known');
  eq(r.rows.map(x => x.key), ['simple', 'complex'], 'simple first');
  const by = byKey(r.rows);
  eq(by.simple.name, 'Simple', 'the owner word');
  eq(by.complex.name, 'Complex', 'the owner word');
  eq(by.simple.definition, SETTINGS.complexity.simple.definition, 'the sample sets the simple definition');
  eq(by.simple.definitionSet, true, 'set in the file');
  // The sample sets no places for simple: the default applies, and says so.
  eq(SETTINGS.complexity.simple.runsOn, undefined, 'the sample sets no simple places');
  eq(by.simple.places, ['Your PC', 'A GitHub-hosted runner', 'Anthropic\'s cloud'], 'the default places, in words');
  eq(by.simple.placesSet, false, 'the default applies');
  // SF-ROUTE-BUILDER-HOST-1: the sample writes the new default of a complex job.
  eq(by.complex.places, ['Your PC', 'Anthropic\'s cloud'], 'the sample lets a complex job run on the PC and in Anthropic\'s cloud');
  eq(by.complex.placesSet, true, 'set in the file');
});

test('a settings file with values that disagree with the defaults shows the file\'s values', () => {
  const s = JSON.parse(JSON.stringify(SETTINGS));
  s.complexity = {
    simple: { definition: 'A one-line fix.', runsOn: ['anthropic-cloud'] },
    complex: { definition: 'Anything else.', runsOn: ['pc', 'github-hosted-runner'] }
  };
  const by = byKey(app.complexityRows(repo(s)).rows);
  eq(by.simple.definition, 'A one-line fix.', 'simple definition');
  eq(by.simple.places, ['Anthropic\'s cloud'], 'simple places');
  eq(by.complex.definition, 'Anything else.', 'complex definition');
  eq(by.complex.places, ['Your PC', 'A GitHub-hosted runner'], 'complex places');
});

test('a settings file of version 4 has no setting complexity: the defaults apply, and the page says so', () => {
  const s = JSON.parse(JSON.stringify(SETTINGS));
  s.schemaVersion = 4;
  delete s.complexity;
  const r = app.complexityRows(repo(s));
  eq(r.known, true, 'known');
  for (const x of r.rows) {
    eq(x.definition, global.COMPLEXITY_DEFAULTS[x.key].definition, x.key + ' default definition');
    eq(x.definitionSet, false, x.key + ' definition not set');
    eq(x.placesSet, false, x.key + ' places not set');
  }
  // SF-ROUTE-BUILDER-HOST-1, review round 1: a file of version 4 keeps the
  // old default of a complex job, the PC only. Version 8 changed it.
  eq(byKey(r.rows).complex.places, ['Your PC'], 'the default of version 4 lets a complex job run on the PC only');
});

test('a value the app cannot read is Not known, never the default', () => {
  const s = JSON.parse(JSON.stringify(SETTINGS));
  s.complexity = { simple: { definition: '', runsOn: [] }, complex: { definition: 7, runsOn: ['pc', 'a-cloud-nobody-named'] } };
  const by = byKey(app.complexityRows(repo(s)).rows);
  eq(by.simple.definition, null, 'an empty definition');
  eq(by.simple.places, null, 'no place');
  eq(by.complex.definition, null, 'a definition that is not text');
  eq(by.complex.places, null, 'a place the factory has no word for');
  const odd = JSON.parse(JSON.stringify(SETTINGS));
  odd.complexity = 'simple';
  const r = app.complexityRows(repo(odd));
  eq(r.rows.map(x => [x.definition, x.places]), [[null, null], [null, null]], 'a setting that is not an object');
  const html = rules(repo(s));
  ok(html.includes('Not known'), 'the page says Not known');
});

test('a settings file the app could not read: the complexities are Not known, with why', () => {
  const e = repo(SETTINGS);
  e.reads.settings = { result: 'failed', readAt: '2026-12-05T12:00:06Z', reason: 'GitHub answered HTTP 502 for the settings file.' };
  const r = app.complexityRows(e);
  eq(r.known, false, 'not known');
  eq(r.why, 'GitHub answered HTTP 502 for the settings file.', 'why');
  eq(r.rows, [], 'no row');
});

test('Settings, Rules shows each definition and its places, escaped, and says a feature waits for you', () => {
  const s = JSON.parse(JSON.stringify(SETTINGS));
  s.complexity.simple.definition = 'Use <b>one</b> file & one test.';
  const html = rules(repo(s));
  ok(html.includes('Use &lt;b&gt;one&lt;/b&gt; file &amp; one test.'), 'the definition, escaped');
  ok(!html.includes('<b>one</b>'), 'no raw markup from the file');
  ok(html.includes(app.esc(SETTINGS.complexity.complex.definition)), 'the complex definition');
  ok(html.includes('Simple') && html.includes('Complex'), 'the owner words');
  ok(html.includes(app.esc('A GitHub-hosted runner')), 'a place');
  ok(html.includes('A feature goes to no builder. It waits for you.'), 'a feature waits for the owner');
  ok(html.includes('Not set. The default applies.'), 'a value not set says so');
});

/* Review round 1 of SF-JOB-FACTS-1: the note after a definition that the
 * file does not set was removed, and every test still passed. Each note is
 * now driven on its own cell: the definition and the places can each be set
 * or not, and the note follows exactly the value that takes the default. */
test('"Not set" follows a definition that takes the default, and only that value', () => {
  const NOTE = 'Not set. The default applies.';
  const count = html => html.split(NOTE).length - 1;
  const defOnly = JSON.parse(JSON.stringify(SETTINGS));
  defOnly.complexity = {
    simple: { runsOn: ['pc'] },
    complex: { definition: 'Anything else.', runsOn: ['pc'] }
  };
  let html = rules(repo(defOnly));
  const DEF = 'The definition is not set. Its default applies.';
  ok(html.includes(app.esc(global.COMPLEXITY_DEFAULTS.simple.definition) + ' ' + DEF), 'the default definition, then the note');
  eq([count(html), html.split(DEF).length - 1], [0, 1], 'one note: only the simple definition takes the default');
  ok(!html.includes('Anything else. ' + NOTE), 'no note after a definition that the file sets');
  const placesOnly = JSON.parse(JSON.stringify(SETTINGS));
  placesOnly.complexity = {
    simple: { definition: 'A one-line fix.' },
    complex: { definition: 'Anything else.', runsOn: ['pc'] }
  };
  html = rules(repo(placesOnly));
  ok(!html.includes('A one-line fix. ' + NOTE), 'no note after a definition that the file sets');
  ok(html.includes(app.esc('Anthropic\'s cloud') + '<br>' + NOTE), 'the default places, then the note');
  eq(count(html), 1, 'one note: only the simple places take the default');
  // The owner's walk of 2026-12-31: a row says it one time, also with both not set.
  const none = JSON.parse(JSON.stringify(SETTINGS));
  delete none.complexity;
  eq(count(rules(repo(none))), 2, 'one note for Simple and one for Complex');
  const both = JSON.parse(JSON.stringify(SETTINGS));
  both.complexity = { simple: { definition: 'A one-line fix.', runsOn: ['pc'] }, complex: { definition: 'Anything else.', runsOn: ['pc'] } };
  eq(count(rules(repo(both))), 0, 'no note when the file sets every value');
});

test('canDo shows no size: an old registry that lists one shows only what the factory still reads', () => {
  const old = JSON.parse(JSON.stringify(REGISTRY));
  old.schemaVersion = 2;
  for (const t of old.workTypes) { if ((t.roles || []).includes('builder')) { t.canDo = (t.canDo || []).concat(['size-S', 'size-M', 'size-L']); } }
  const rows = app.routingRows(repo(SETTINGS, old)).rows;
  ok(rows.length > 0, 'builders');
  for (const x of rows) { ok(!x.canDo.some(c => /size/i.test(c)), 'no size word for ' + x.key); }
  const pc = rows.find(x => x.key === 'claude-code-pc-builder');
  ok(pc.canDo.includes('A risky job'), 'a risky job, in words');
  const types = app.workTypeRows(repo(SETTINGS, old), app.boardOf(repo(SETTINGS, old)));
  for (const g of types.groups) { for (const x of g.rows) { ok(!x.canDo.some(c => /size/i.test(c)), 'no size word on Work types for ' + x.key); } }
});

/* Review round 2 of SF-JOB-FACTS-1: canDo has no size now, so a cloud
 * builder's list is empty. "None" beside "Gets jobs" read as "takes no job",
 * while the builder takes every job with no special need. */
test('an empty canDo says the builder takes any job with no special need, never "None"', () => {
  const WORDS = 'Any job with no special need';
  const e = repo(SETTINGS);
  const agent = app.routingRows(e).rows.find(x => x.key === 'copilot-coding-agent');
  eq(REGISTRY.workTypes.find(t => t.key === 'copilot-coding-agent').canDo, [], 'the sample gives the agent an empty canDo');
  eq(agent.canDo, [WORDS], 'routing rules: the words for an empty list');
  const pc = app.routingRows(e).rows.find(x => x.key === 'claude-code-pc-builder');
  ok(!pc.canDo.includes(WORDS), 'a builder with special needs lists them, not the words');
  const html = rules(e);
  const at = html.indexOf('. GitHub Copilot cloud agent</b>');
  ok(at > 0, 'the row of the agent is on the page');
  const row = html.slice(at, html.indexOf('</div></div>', at));
  ok(row.includes('It can take: any job with no special need.'), 'the row shows the words');
  ok(!/none/i.test(row), 'the row does not say None');
  const types = app.workTypeRows(e, app.boardOf(e));
  const t = types.groups.flatMap(g => g.rows).find(x => x.key === 'copilot-coding-agent');
  eq(t.canDo, [WORDS], 'work types: the words for an empty list');
  const typeOf = r => app.typeHTML(r, modelOf(app, e));
  const panel = typeOf(t);
  ok(panel.includes('<dt>Can take</dt><dd>' + app.esc(WORDS) + '</dd>'), 'the opened work type shows the words');
  // Routing gives no job to a reviewer: its empty list never reads as "any job".
  const rev = types.groups.flatMap(g => g.rows).find(x => x.key === 'claude-reviewer');
  eq(rev.canDo, [], 'a reviewer keeps an empty list');
  const revPanel = typeOf(rev);
  ok(revPanel.includes('<dt>Can take</dt><dd>Not a builder. Routing gives it no job.</dd>'), 'the opened reviewer says it is not a builder');
  ok(!revPanel.includes(WORDS) && !revPanel.includes('<dt>Can take</dt><dd>None</dd>'), 'the opened reviewer shows neither the words nor None');
  // An old registry whose list held only sizes reads as empty too.
  const old = JSON.parse(JSON.stringify(REGISTRY));
  old.schemaVersion = 2;
  old.workTypes.find(x => x.key === 'copilot-coding-agent').canDo = ['size-S', 'size-M'];
  eq(app.routingRows(repo(SETTINGS, old)).rows.find(x => x.key === 'copilot-coding-agent').canDo, [WORDS], 'only sizes: the words');
});

/* SF-ROUTE-BUILDER-HOST-1 (the owner's decision of 2026-12-15) and
 * SF-RISKY-PC-ONLY-1: routing gives a risky job only to a builder on the PC
 * or in Anthropic's cloud, whatever canDo says. The module holds the rule in
 * Get-SfRiskyJobPlace; one fixture holds the module and the page to it. The
 * page must not say that a builder at another place takes a
 * risky job. */
const RISKY = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/risky-job-places.json'), 'utf8'));

test('the risky job places of the page are the places of the fixture', () => {
  eq(global.RISKY_JOB_PLACES, RISKY.places, 'the places');
  eq(RISKY.places, ['pc', 'anthropic-cloud'], 'the fixture holds the decision of 2026-12-15');
  let n = 0;
  for (const c of RISKY.cases) { eq(app.riskyJobPlace(c.runsOn), c.risky, c.runsOn); n++; }
  eq(n, 8, 'every case ran');
  eq(app.riskyJobPlace(undefined), false, 'no place is no risky job');
});

/* A registry where the Copilot coding agent lists risky-path and runs at the
 * given place. */
function riskyAgent(runsOn) {
  const reg = JSON.parse(JSON.stringify(REGISTRY));
  const a = reg.workTypes.find(t => t.key === 'copilot-coding-agent');
  a.canDo = ['risky-path'];
  a.runsOn = runsOn;
  return reg;
}

test('Can take says "A risky job" only for a builder on the PC or in Anthropic\'s cloud', () => {
  const rows = byKey(app.routingRows(repo(SETTINGS)).rows);
  ok(rows['claude-cloud-builder'].canDo.includes('A risky job'), 'the Claude cloud builder takes a risky job');
  ok(rows['claude-code-pc-builder'].canDo.includes('A risky job'), 'a PC builder takes a risky job');
  for (const c of RISKY.cases.filter(x => /^[a-z-]+$/.test(x.runsOn))) {
    const e = repo(SETTINGS, riskyAgent(c.runsOn));
    const agent = app.routingRows(e).rows.find(x => x.key === 'copilot-coding-agent');
    eq(agent.canDo.includes('A risky job'), c.risky, 'routing rules, ' + c.runsOn);
    if (!c.risky) { eq(agent.canDo, ['Any job with no special need'], 'routing rules, ' + c.runsOn + ': no risky job, so no special need'); }
    const t = app.workTypeRows(e, app.boardOf(e)).groups.flatMap(g => g.rows).find(x => x.key === 'copilot-coding-agent');
    eq(t.canDo.includes('A risky job'), c.risky, 'work types, ' + c.runsOn);
  }
});

test('Settings, Rules says where a risky job may go', () => {
  const html = rules(repo(SETTINGS));
  // The head is fixed text of the page, not data, so it is not escaped.
  ok(html.includes('A risky job goes only to a builder on your PC or in Anthropic\'s cloud.'), 'the rule, in words');
});

/* SF-ROUTE-BUILDER-HOST-1, review round 1: settings version 8 changed the
 * default places of a complex job. A file of version 2 to 7 that does not
 * give them keeps the PC only. One fixture holds the module's
 * Get-SfComplexPlaceDefault and the page's complexPlaceDefault to the same
 * rule. A version the reader does not read has no default: Not known. */
const BY_VERSION = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/complex-places-by-version.json'), 'utf8'));

test('the default places of a complex job follow the version of the settings file, as the fixture says', () => {
  let n = 0;
  for (const c of BY_VERSION.cases) { eq(app.complexPlaceDefault(c.schemaVersion), c.complexRunsOn, 'version ' + c.schemaVersion); n++; }
  // SF-MERGE-WORKFLOW-1 added version 9 on purpose, and SF-RISKY-GLOB-1 version 10.
  eq(n, 9, 'every case ran');
  const newest = BY_VERSION.cases[BY_VERSION.cases.length - 1];
  eq(newest.complexRunsOn, global.COMPLEXITY_DEFAULTS.complex.runsOn, 'the newest version has the default of the page and the schema');
  for (const v of BY_VERSION.notRead.concat([null, undefined, '7', 7.5, true])) { eq(app.complexPlaceDefault(v), null, 'no default for ' + JSON.stringify(v)); }
});

test('a version 7 file shows the PC only for a complex job; a version 8 file shows the PC and Anthropic\'s cloud', () => {
  for (const [version, words] of [[7, ['Your PC']], [5, ['Your PC']], [8, ['Your PC', 'Anthropic\'s cloud']]]) {
    const s = JSON.parse(JSON.stringify(SETTINGS));
    s.schemaVersion = version;
    s.complexity = { simple: { definition: 'One file.' } };
    const by = byKey(app.complexityRows(repo(s)).rows);
    eq(by.complex.places, words, 'version ' + version);
    eq(by.complex.placesSet, false, 'version ' + version + ': the default applies');
    eq(by.simple.places, ['Your PC', 'A GitHub-hosted runner', 'Anthropic\'s cloud'], 'version ' + version + ': the simple default did not change');
  }
  const given = JSON.parse(JSON.stringify(SETTINGS));
  given.schemaVersion = 7;
  given.complexity = { complex: { runsOn: ['anthropic-cloud'] } };
  eq(byKey(app.complexityRows(repo(given)).rows).complex.places, ['Anthropic\'s cloud'], 'a version 7 file that gives the places keeps them');
});

test('a settings file of a version the page does not know: the default places of a complex job are Not known', () => {
  const s = JSON.parse(JSON.stringify(SETTINGS));
  // SF-RISKY-GLOB-1: version 10 is read now; 11 is the first one past it.
  s.schemaVersion = 11;
  delete s.complexity;
  const by = byKey(app.complexityRows(repo(s)).rows);
  eq(by.complex.places, null, 'Not known, never a guess');
  ok(rules(repo(s)).includes('Not known'), 'the page says Not known');
});

/* SF-RISK-LABEL-CASE-1: a risk label counts in any case. The module's
 * Test-SfRiskLabel and the page are held to one fixture. The board is
 * read, so a rule that nothing calls fails too. */
const RISK_LABELS = JSON.parse(fs.readFileSync(path.join(REPO, 'tests/fixtures/risk-labels.json'), 'utf8'));

test('a job is risky for each label that the shared fixture calls risky, and for no other', () => {
  let n = 0;
  for (const c of RISK_LABELS.cases) {
    const e = repo(SETTINGS);
    e.jobs[0].labels = ['factory:building', c.label, 'round:1'];
    const v = app.boardOf(e).jobs.find(x => x.issue === e.jobs[0].issue);
    eq(v.risky, c.risky, JSON.stringify(c.label));
    n++;
  }
  eq(n, 18, 'every case ran');
});

test('the page has one compare of a risk label: isRiskLabel', () => {
  // A string or a pattern that holds risk: with no space after it. A pattern
  // where risk and the colon are apart is not found.
  const NAME = /['"`^*]risk:(?! )/gi;
  eq('l.startsWith(\'risk:\')'.match(NAME).length, 1, 'the matcher finds a planted compare');
  const page = fs.readFileSync(path.join(REPO, PAGE), 'utf8');
  eq((page.match(NAME) || []).length, 1, 'one place in the page');
  ok(/['"`^]risk:/i.test(app.isRiskLabel.toString()), 'and it is isRiskLabel');
  const dir = path.join(REPO, 'src/app/external');
  const files = fs.readdirSync(dir, { recursive: true }).filter(f => f.endsWith('.js'));
  ok(files.length > 0, 'there are files to read');
  for (const f of files) { eq((fs.readFileSync(path.join(dir, f), 'utf8').match(NAME) || []).length, 0, f); }
});

run('app job facts');
