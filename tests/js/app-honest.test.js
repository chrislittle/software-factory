/* SF-APP-HONEST-1: each screen says which file and field holds a value, that
 * the app cannot change it, and which values no code of the factory uses yet.
 *
 * What is proven here, by running the page's own functions:
 * - every field of the two schemas (target-settings and work-types) is named
 *   on a screen or in the work type panel, so a new field cannot stay hidden;
 * - every screen that shows such a value names its file and how to change it;
 * - the model says "Not used by the factory yet to start a worker";
 * - NOT_USED_YET is held to the module's source, both ways: a marked setting
 *   has no reader there, and a setting with no reader is marked;
 * - a value that is missing or has a wrong form is Not known, or "Not set"
 *   for a field the file may leave out, never a default.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, test, eq, ok, run, REPO } = require('./_harness');

const json = f => JSON.parse(fs.readFileSync(path.join(REPO, f), 'utf8'));
const SAMPLE = json('schemas/samples/app-snapshot.json');
const REGISTRY = json('schemas/samples/work-types.json');
const SETTINGS = json('schemas/samples/target-settings.json');
const DEMO = json('src/app/demo/demo-snapshot.json');
const CATALOG = json('src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json');
const SETTINGS_SCHEMA = json('schemas/target-settings.schema.json');
const TYPE_SCHEMA = json('schemas/work-types.schema.json');

const app = liftPage('src/app/index.html').app;
const copy = x => JSON.parse(JSON.stringify(x));
const NOT_USED = 'Not used by the factory yet';
const HOW = 'To change a value, change that file with a pull request.';

/* The sample's first repository with the given settings and registry. */
function repo(settings, registry) {
  const e = copy(SAMPLE.repositories[0]);
  e.reads.settings = { result: 'ok', readAt: '2026-11-28T12:00:06Z', reason: null };
  e.settings = { result: 'ok', document: copy(settings || SETTINGS), reason: null };
  e.reads.registry = { result: 'ok', readAt: '2026-11-28T12:00:07Z', reason: null };
  e.registry = { result: 'ok', document: copy(registry || REGISTRY), reason: null };
  return e;
}
function modelOf(entry) {
  const board = app.boardOf(entry);
  return { entry, board, lists: { known: true, actions: [], problems: [], activity: [] }, sourceKind: 'server', list: null, now: Date.parse('2026-11-28T12:30:00Z'),
    filter: { workType: 'all', show: 'all', q: '' }, arrange: 'stage', tab: 'actions', wide: true,
    tables: { backlog: { tab: 'all', sort: 'issue', dir: -1, page: 0, per: 25, q: '' }, history: { sort: 'issue', dir: -1, page: 0, per: 25, q: '' } } };
}
const screen = (key, entry) => app.screenHTML(key, modelOf(entry || repo()));
const text = html => html.replace(/<[^>]*>/g, ' ').replace(/&#39;/g, "'").replace(/\s+/g, ' ');
const fieldsIn = html => [...html.matchAll(/<span class="fld">([^<]+)<\/span>/g)].map(m => m[1]);
const settingsBy = s => Object.fromEntries(app.settingsRows(repo(s)).rows.map(([label, value]) => [label, value]));
function typeRow(entry, key) {
  return app.workTypeRows(entry, app.boardOf(entry)).groups.flatMap(g => g.rows).find(r => r.key === key);
}

/* The settings of the schema, one path for each: an object with properties is
 * opened, a list is one setting. */
function leaves(props, prefix) {
  return Object.entries(props).flatMap(([k, v]) => (v.properties ? leaves(v.properties, prefix + k + '.') : [prefix + k]));
}
const SETTING_FIELDS = leaves(SETTINGS_SCHEMA.properties, '').filter(f => f !== 'schemaVersion');
const TYPE_FIELDS = Object.keys(TYPE_SCHEMA.$defs.workType.properties);

// ---- every field has a place on screen ----------------------------------------------

test('every setting of the settings schema is named on a screen', () => {
  ok(SETTING_FIELDS.length > 30 && SETTING_FIELDS.includes('risk.layer2ScanPaths'), 'the walk read the schema: ' + SETTING_FIELDS.length);
  const shown = new Set(['versions', 'releases', 'repository', 'routing', 'version-rules', 'compute', 'settings'].flatMap(k => fieldsIn(screen(k))));
  eq(SETTING_FIELDS.filter(f => !shown.has(f)), [], 'settings that no screen names');
  eq([...shown].filter(f => !SETTING_FIELDS.includes(f) && !TYPE_FIELDS.includes(f) && f !== 'testRecord'), [], 'names that are no field');
});

test('every field of a work type is named in the work type panel', () => {
  ok(TYPE_FIELDS.length > 15, 'the schema was read');
  const e = repo();
  const shown = fieldsIn(app.typeDrawerBody(typeRow(e, 'claude-code-pc-builder')));
  eq(TYPE_FIELDS.filter(f => !shown.includes(f)), [], 'fields the panel does not name');
  eq(shown.filter(f => !TYPE_FIELDS.includes(f)), [], 'names that are no field');
});

/* SF-WORKER-TIME-LIMIT-1 (design section 14.3): the panel shows the time
 * limit of one run, and never reads a missing one as "no limit". */
test('the work type panel shows the time limit of one run, or Not known', () => {
  const words = (key, change) => {
    const e = JSON.parse(JSON.stringify(repo()));
    change(e.registry.document.workTypes.find(t => t.key === key));
    return text(app.typeDrawerBody(typeRow(e, key)));
  };
  ok(words('claude-reviewer', t => { t.timeLimitMinutes = 90; }).includes('90 minutes for one run'), 'the value of the registry');
  for (const bad of [undefined, null, 0, 1.5, '90']) {
    const w = words('claude-reviewer', t => { if (bad === undefined) { delete t.timeLimitMinutes; } else { t.timeLimitMinutes = bad; } });
    ok(/Time limit\s*timeLimitMinutes\s*Not known/.test(w), 'Not known for ' + JSON.stringify(bad));
  }
  ok(words('routine-decider', () => {}).includes('None: it gets no start record'), 'an entry with no start record');
});

test('each screen that shows a value of a file names the file, its fields and how to change it', () => {
  const S = '.factory/settings.json', R = '.factory/work-types.json';
  const want = {
    live: [R], versions: [S], releases: [S], repository: [S], 'work-types': [R], routing: [R, S], 'version-rules': [S], compute: [R, S], settings: [S]
  };
  for (const [key, files] of Object.entries(want)) {
    const t = screen(key), words = text(t);
    for (const f of files) { ok(t.includes('<span class="mono">' + f + '</span>'), key + ' names ' + f); }
    eq(words.split(HOW).length - 1, files.length, key + ' says how to change each file');
    ok(words.includes('The app cannot change these values.'), key + ' says the app cannot');
    ok(fieldsIn(t).length > 0, key + ' names a field');
  }
  // Text that reads no value of a file claims none.
  for (const key of ['backlog', 'history', 'trends', 'connections']) { ok(!text(screen(key)).includes(HOW), key + ' shows no such value'); }
});

// ---- the model ------------------------------------------------------------------------

/* Two matchers for a field of a registry entry, so that neither can hide a
 * mistake of the other. WorkTypeRegistry.ps1 checks the form of a document,
 * and the bootstrap reads its own catalogue (HOLDERS): neither is a use.
 *
 * typeReaders: a read from a variable that holds an entry ($entry['x'],
 * $_['x'], $item.Entry['x'], $known[0]['x']). A field with no mark needs one.
 *
 * typeMentions: any code that names the field in quotes or after a dot,
 * whatever holds the entry. A marked field may have none, so a read in a form
 * that this file does not know fails the test. The status document of a job
 * and the step table's context have a ciRunners of their own (OTHER_DOCUMENTS). */
const REGISTRY_READER = 'WorkTypeRegistry.ps1';
function typeReaders(field, files) {
  const re = new RegExp("\\$(?:[\\w.]*entry|_|known|place|chosen|other|old|new)(?:\\[0\\])?(?:\\[['\"]" + field + "['\"]\\]|\\." + field + "\\b)(?!\\s*=[^=])", 'i');
  return files.filter(x => x.name !== REGISTRY_READER && re.test(x.code)).map(x => x.name);
}
/* Code that names a field of ANOTHER document with the same name. One line
 * for each: the field, what the document is, and one of
 * - holder: the variable that holds the document ($Job['x'] and $Job.x);
 * - listIn: the file that has the name in a plain list of field names. The
 *   order of that list does not matter, and an index ['x'] there still counts. */
const OTHER_DOCUMENTS = [
  { field: 'ciRunners', what: 'the job of the step table', holder: 'Job' },
  { field: 'ciRunners', what: 'the context of the step table', holder: 'Context' },
  { field: 'ciRunners', what: 'the status comment that the merge command reads', holder: 'Existing' },
  { field: 'ciRunners', what: 'the fields of the step table\'s job', listIn: 'Get-SfNextStep.ps1' },
  { field: 'ciRunners', what: 'the fields of the status comment', listIn: 'DoneMeans.ps1' }
];
const MENTION_HELP = 'marked, but the module names the field. If the code reads a registry entry: remove the mark from NOT_USED_YET in src/app/index.html, and add the form to typeReaders if it is new. '
  + 'If the code reads another document: add one line for it to OTHER_DOCUMENTS in tests/js/app-honest.test.js';
function typeMentions(field, files, others) {
  const re = new RegExp("['\"]" + field + "['\"]|\\." + field + '\\b', 'i');
  const rest = x => (others || OTHER_DOCUMENTS).filter(o => o.field === field && (o.holder || o.listIn === x.name)).reduce((code, o) => code.replace(o.holder
    ? new RegExp('\\$' + o.holder + "(?:\\[['\"]" + field + "['\"]\\]|\\." + field + '\\b)', 'gi')
    : new RegExp("(?<!\\[)['\"]" + field + "['\"]", 'gi'), ''), x.code);
  return files.filter(x => x.name !== REGISTRY_READER && re.test(rest(x))).map(x => x.name);
}

test('a field of the registry is marked as not used exactly when no code of the module reads it', () => {
  const read = code => typeReaders('product', [{ name: 'x', code }]).length;
  const named = (code, field) => typeMentions(field || 'product', [{ name: 'x', code }]).length;
  const reads = ["$entry['product']", "$_['product'].Count", "$entry[0]['product']", "$item.Entry['product']", "$p2.Item.Entry[\"product\"]", '$Entry.product', "$known[0]['product']", "$placeEntry['product']"];
  eq(reads.map(read), reads.map(() => 1), 'typeReaders finds each form that the module uses');
  eq([read("$entry['product'] = 'x'"), read("$Job['product']")], [0, 0], 'an assignment and another document are no read');
  const odd = reads.concat("$b['product']", "$anything.Deep.Thing['product']", "foreach ($f in 'product') { $entry[$f] }", "$entry.Contains('product')", '$x.product');
  eq(odd.map(c => named(c)), odd.map(() => 1), 'typeMentions finds every form');
  eq([named("$Job['ciRunners']", 'ciRunners'), named("$item.Entry['ciRunners']", 'ciRunners')], [0, 1], 'the ciRunners of a job is another field');
  // An exception takes out its own document only: a true reader still fails.
  const except = (code, name) => typeMentions('product', [{ name: name || 'x', code }],
    [{ field: 'product', what: 'planted', holder: 'release' }, { field: 'product', what: 'planted', listIn: 'List.ps1' }]).length;
  eq([named('$release.product'), except('$release.product'), except("$Release['product']")], [1, 0, 0], 'another document, with no exception and with one');
  eq([except("$item.Entry['product']"), except("$release.product; $x = $item.Entry['product']"), except("$releaseNote['product']")], [1, 1, 1], 'a true reader still fails');
  eq([except("'z', 'product', 'a'", 'List.ps1'), except("'z', 'product', 'a'", 'Other.ps1'), except("$entry['product']", 'List.ps1')], [0, 1, 1], 'a list of names, in its own file only');
  eq(typeMentions('paidBy', [{ name: 'x', code: '$release.paidBy' }], [{ field: 'product', what: 'planted', holder: 'release' }]).length, 1, 'an exception is for its own field');
  const files = moduleCode();
  const unread = TYPE_FIELDS.filter(f => !typeReaders(f, files).length);
  ok(unread.length > 0 && unread.length < 8, 'fields with no reader: ' + unread.join(', '));
  eq(TYPE_FIELDS.filter(f => app.notUsedYet('registry', f)), unread, 'the marks');
  eq(unread.flatMap(f => typeMentions(f, files).map(n => f + ' in ' + n)), [], MENTION_HELP);
  const panel = app.typeDrawerBody(typeRow(repo(), 'claude-code-pc-builder'));
  for (const f of unread) {
    const at = panel.indexOf('<span class="fld">' + f + '</span>');
    ok(panel.slice(at, panel.indexOf('</dd>', at)).includes(NOT_USED), f + ' in the work type panel');
  }
  // The item that tracks these fields names each one.
  const item = fs.readFileSync(path.join(REPO, 'docs/backlog/sf-settings-unused-1-settings-that-no-part-uses.md'), 'utf8');
  eq(unread.filter(f => !item.includes('| registry | `' + f + '` |')), [], 'fields the item does not name');
});

test('the Model column, the work type panel and the job panel say that the factory does not use the model', () => {
  const e = repo();
  e.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  const types = screen('work-types', e);
  const head = types.match(/<th scope="col">Model<br><span class="thn">([^<]*)<\/span><\/th>/);
  ok(head, 'the Model column has a note');
  eq(head[1], NOT_USED + ' to start a worker', 'the note of the column');
  const panel = app.typeDrawerBody(typeRow(e, 'claude-code-pc-builder'));
  ok(new RegExp('<dd>Claude Opus 5\\.6<br><span class="note">' + NOT_USED + ' to start a worker\\. The tool uses the model that is set in the tool\\.</span></dd>').test(panel), 'the work type panel');
  const board = app.boardOf(e);
  const job = app.jobDrawerBody(board.jobs.find(v => v.issue === 47), e, 'overview');
  ok(job.includes('<dt>Builder</dt><dd>Claude Code builder on the PC</dd>'), 'the builder has no model behind its name');
  ok(job.includes('<dt>Models</dt><dd><b>Builder.</b> Asked for: Claude Opus 5.6. Used: Not known.<br>') && job.includes('<br><span class="note">The model asked for: ' + NOT_USED.toLowerCase() + ' to start a worker.'), 'the model of the job says it');
  ok(text(job).includes(HOW) && fieldsIn(job).includes('model'), 'the job panel names the field');
  for (const [where, html] of [['Work types', types], ['the job panel', job]]) {
    ok(html.includes('<span class="fld">model</span> (' + NOT_USED.toLowerCase() + ' to start a worker)'), where + ' marks the field model');
  }
});

test('a job whose work type is not known shows its model as Not known, with no claim about a file', () => {
  const e = repo();
  const j = e.jobs.find(x => x.issue === 47);
  j.labels = ['factory:building', 'round:1'];
  j.status = { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null };
  const v = app.boardOf(e).jobs.find(x => x.issue === 47);
  const html = app.jobDrawerBody(v, e, 'overview');
  ok(html.includes('<dt>Models</dt><dd><b>Builder.</b> Asked for: Not known. Used: Not known.<br><span class="note">Only a Claude worker in Anthropic&#39;s cloud says which model it used.</span></dd>'), 'the model');
  ok(!text(html).includes(HOW), 'no file note for a value that was not read');
});

test('no model text says that a measured model is still to be measured', () => {
  for (const [name, reg] of [['catalogue', CATALOG], ['sample', REGISTRY], ['Copilot sample', json('schemas/samples/work-types.copilot-only.json')], ['demo', DEMO.repositories[0].registry.document]]) {
    const cli = reg.workTypes.filter(t => /^copilot-cli-/.test(t.key));
    ok(cli.length >= 3, name + ' has the Copilot CLI entries');
    eq(reg.workTypes.filter(t => /to be measured/i.test(t.model)).map(t => t.key), [], name);
    eq([...new Set(cli.map(t => t.model))], ['The model set in GitHub Copilot CLI, or fixed by an organization setting'], name + ' names no model');
  }
});

// ---- values that nothing uses -----------------------------------------------------------

/* The module's code, with no comment, in the files that could use a setting.
 * The reader, its field table and the bootstrap (which writes the first file)
 * hold every field, and using none of them is what the mark says. */
const HOLDERS = ['Get-SfTargetSettingsField.ps1', 'Read-SfTargetSettings.ps1', 'BootstrapPlan.ps1'];
function moduleCode() {
  const out = [];
  const walk = dir => {
    for (const f of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, f.name);
      if (f.isDirectory()) { walk(full); }
      else if (/\.ps1$/.test(f.name) && !HOLDERS.includes(f.name)) {
        out.push({ name: f.name, code: fs.readFileSync(full, 'utf8').replace(/<#[\s\S]*?#>/g, '').replace(/(^|\s)#.*$/gm, '$1') });
      }
    }
  };
  walk(path.join(REPO, 'src/SoftwareFactory'));
  return out;
}
const FIELD_USE = {
  // Names that other documents use too: only a read from the settings counts.
  ciRunners: /settings\)?\.ciRunners\b|settings\[['"]ciRunners/i,
  release: /settings\)?\.release\b|settings\[['"]release['"]/i
};
// The check of this file refuses a target with no region. No code uses the
// region: the Azure Functions app is not built (SF-FUNCTION-FALLBACK-1).
const CHECK_ONLY = { 'coordinator.azureRegion': ['Get-SfCoordinatorSettingsProblem.ps1'] };
function readersOf(field, files) {
  const top = field.split('.')[0];
  const re = FIELD_USE[top] || new RegExp('\\b' + field.split('.').pop() + '\\b');
  return files.filter(f => !(CHECK_ONLY[field] || []).includes(f.name) && re.test(f.code)).map(f => f.name);
}

test('a setting is marked as not used exactly when no code of the module reads it', () => {
  const files = moduleCode();
  ok(files.length > 50, 'module files read: ' + files.length);
  ok(readersOf('release.workflow', [{ name: 'x', code: '$settings.release.workflow' }]).length === 1, 'the release matcher finds a read');
  ok(readersOf('ciRunners', [{ name: 'x', code: '$Settings.ciRunners' }]).length === 1, 'the runner matcher finds a read');
  const marked = SETTING_FIELDS.filter(f => app.notUsedYet('settings', f));
  ok(marked.length > 10, 'marked settings: ' + marked.length);
  eq(marked.filter(f => readersOf(f, files).length), [], 'marked, but the module reads it');
  eq(SETTING_FIELDS.filter(f => !app.notUsedYet('settings', f) && !readersOf(f, files).length), [], 'not marked, and nothing reads it');
  eq(global.NOT_USED_YET.filter(x => !SETTING_FIELDS.some(f => ('settings:' + f + '.').startsWith(x + '.')) && !TYPE_FIELDS.includes(x.replace('registry:', ''))), [], 'marks that are no field');
});

test('a field name that only starts like a marked one is not marked', () => {
  eq(app.notUsedYet('settings', 'release.workflow'), true, 'a field in a marked object');
  eq(app.notUsedYet('settings', 'releaseNotes'), false, 'another field');
  eq(app.notUsedYet('registry', 'release'), false, 'another file');
});

test('the screens say it beside each value that nothing uses', () => {
  const rows = screen('settings').split('<div class="lrow">');
  const row = f => rows.find(r => r.includes('<span class="fld">' + f + '</span>'));
  for (const f of ['spendLimits.azureUsdPerMonth', 'laterVersionBuilderShare', 'paidTests', 'ciRunners', 'release.workflow', 'coordinator.azureRegion']) {
    ok(row(f).includes(NOT_USED), f + ' is marked');
  }
  for (const f of ['owners', 'controlIssue', 'trustedSources', 'versionInWork', 'coordinator.lockIssue', 'gamingCheck']) { ok(!row(f).includes(NOT_USED), f + ' is not marked'); }
  // SF-DECIDER-WORKFLOW-1: one rule reads this limit, and nothing counts the
  // spend. So the row says neither "not used" nor nothing.
  ok(!row('spendLimits.claudeApiUsdPerMonth').includes(NOT_USED), 'the Claude API limit is not marked');
  ok(text(row('spendLimits.claudeApiUsdPerMonth')).includes('With 0, the decider starts no model with an API key. Nothing counts the spend yet.'), 'the Claude API limit says what reads it');
  eq(rows.filter(r => r.includes('Nothing counts the spend yet.')).length, 1, 'only that row says it');
  const rules = text(screen('version-rules'));
  ok(rules.includes('The factory does not use the limits yet.'), 'Version rules');
  ok(!rules.includes('never filled past a limit'), 'the old claim is gone');
  const rel = text(screen('releases'));
  ok(rel.includes('The factory starts no release step yet.'), 'Releases');
  ok(!rel.includes(' The factory starts it.'), 'no step claims that the factory starts it');
  const limits = text(screen('version-rules')).split(NOT_USED.toLowerCase()).length - 1;
  eq(limits, 8, 'each limit field is marked');
});

// ---- the rows that no screen had --------------------------------------------------------

test('Settings shows the trusted sources, the paid tests, the lock issue, the Azure region and the checks', () => {
  const s = copy(SETTINGS);
  s.trustedSources = [{ kind: 'coordinator', login: 'contoso-owner', performedViaGitHubApp: 'claude' }, { kind: 'layer2ScanRecord', login: 'contoso-deputy', performedViaGitHubApp: null }];
  s.coordinator = { lockIssue: 12, azureRegion: 'eastus2' };
  s.controlIssue = 3;
  const by = settingsBy(s);
  eq(by['Trusted sources'], ['The coordinator: contoso-owner, through the GitHub App claude', 'The layer-2 scan record: contoso-deputy, with no GitHub App'], 'one line for each source');
  eq(by['Paid tests'], ['paid-service-check: ' + SETTINGS.paidTests[0].what], 'paid tests');
  eq(by['Lock issue of the coordinator'], '#12', 'lock issue, not the control issue');
  eq(by['Azure region of the coordinator'], 'eastus2', 'region');
  eq(by['The gaming check'], 'On', 'gaming check');
  eq(by['Paths that need no test record'], 'docs/**', 'test record paths');
  eq(by['Test command of the test record'], SETTINGS.testRecord.testCommand.join(' '), 'test command');
  eq(by['Test files of the test record'], 'tests/**/*.Tests.ps1', 'test files');
  const html = screen('settings', repo(s));
  ok(html.includes('contoso-deputy, with no GitHub App'), 'the screen shows the rows');
});

test('each kind of trusted source, need and role of an agent file of the schemas has its words', () => {
  const kinds = SETTINGS_SCHEMA.properties.trustedSources.items.properties.kind.enum;
  eq(Object.keys(global.SOURCE_KIND_WORDS).sort(), kinds.slice().sort(), 'kinds');
  eq(Object.keys(global.NEEDS_WORDS).sort(), TYPE_SCHEMA.$defs.workType.properties.needs.enum.slice().sort(), 'needs');
  const s = copy(SETTINGS);
  s.trustedSources = [{ kind: 'stranger', login: 'contoso-x' }];
  eq(settingsBy(s)['Trusted sources'], ['Not known: contoso-x, GitHub App: Not known'], 'a kind and an App the page cannot read');
});

test('the work type panel shows what the entry needs, its agent file, its probes, its scripts and your choice', () => {
  const e = repo();
  const r = typeRow(e, 'copilot-coding-agent');
  eq(r.needs, 'The GitHub Copilot cloud agent', 'needs');
  eq(r.agentFile, 'None in the registry', 'no agent file');
  eq(r.accepted, 'Yes', 'the owner accepted it');
  eq(r.measuredBy, 'SF-COPILOT-AGENT-1', 'probes');
  const pc = typeRow(e, 'claude-code-pc-builder');
  eq(pc.agentFile, '.claude/agents/factory-builder.md', 'agent file');
  eq(pc.accepted, 'No', 'not accepted');
  eq(pc.order, '30', 'order');
  const body = app.typeDrawerBody(pc);
  for (const w of ['Claude Code or a Claude plan', '.claude/agents/factory-builder.md', '.factory/work-types/claude-code-pc-builder/stop.ps1']) { ok(body.includes(w), 'the panel shows ' + w); }
});

test('Routing rules shows the paths that need your layer-2 scan, apart from the security pass paths', () => {
  const s = copy(SETTINGS);
  s.risk = { securityPassPaths: ['src/a/**'], layer2ScanPaths: ['infra/b/**'] };
  const html = screen('routing', repo(s));
  const at = html.indexOf('layer-2 scan</h3>');
  ok(at > 0, 'the heading');
  ok(html.indexOf('src/a/**') < at && html.indexOf('infra/b/**') > at, 'each list is under its own heading');
});

// ---- missing or wrong values --------------------------------------------------------------

test('a required setting that is missing is Not known, never None or a default', () => {
  const by = settingsBy({ schemaVersion: 9 });
  for (const k of ['The factory merges by itself', 'Control issue', 'Owners', 'Version in work', 'Release workflow', 'CI runners', 'Security pass list of the settings file',
    'Paths that need the security pass and your layer-2 scan', 'Trusted sources', 'Paid tests', 'Spend limit: Azure, US dollars a month']) { eq(by[k], 'Not known', k); }
  for (const k of ['Public repository', 'Later release steps', 'Builder slots kept for later versions', 'Lock issue of the coordinator', 'Azure region of the coordinator',
    'Paths that need no test record', 'Test command of the test record', 'Test files of the test record']) { ok(/^Not set/.test(by[k]), k + ': ' + by[k]); }
  eq(app.versionFacts(repo({ schemaVersion: 9 })).inWork, 'Not known', 'version in work');
  ok(!text(screen('routing', repo({ schemaVersion: 9 }))).match(/(?:Security pass list of the settings file|layer-2 scan) (?:Field[^.]*)?(?:None|No path)/), 'Routing does not say None');
});

test('each mergeCall of the schema has its own words, and another value has none', () => {
  const words = v => settingsBy(Object.assign(copy(SETTINGS), { mergeCall: v }))['Who makes the merge call'];
  const all = SETTINGS_SCHEMA.properties.mergeCall.enum;
  const said = all.map(words);
  ok(!said.includes('Not known'), 'each value has words: ' + said.join(' | '));
  eq(new Set(said).size, all.length, 'no two values say the same');
  ok(said[all.findIndex(v => /^coordinator-/.test(v))].startsWith('The coordinator.'), 'the coordinator');
  ok(said[all.indexOf('azure-functions')].includes('no such app yet'), 'the Azure Functions app is not built');
  eq(['somebody', 'coordinator', 'toString', 4].map(words), ['Not known', 'Not known', 'Not known', 'Not known'], 'other values');
});

test('a sentence behind "Not set" says what the reader\'s default does', () => {
  const table = fs.readFileSync(path.join(REPO, 'src/SoftwareFactory/Private/settings/Get-SfTargetSettingsField.ps1'), 'utf8');
  const line = name => { const m = table.match(new RegExp("@\\{ Name = '" + name + "';[^\\n]*")); ok(m, 'the field table has ' + name); return m[0]; };
  ok(line('mergeCall').includes("Default = 'not-decided'"), 'the default of mergeCall');
  ok(line('gamingCheck').includes('Default = $false'), 'the default of gamingCheck');
  ok(!line('testRecord').includes('Default'), 'testRecord has no default, and Test-SfTestRecordOn reads none as off');
  const none = settingsBy({ schemaVersion: 9 });
  // The coordinator turns not-decided into owner-command, and the merge
  // command merges for it: "no part makes the merge call" was false (review).
  const map = fs.readFileSync(path.join(REPO, 'src/SoftwareFactory/Private/coordinator/CoordinatorJob.ps1'), 'utf8');
  ok(/'not-decided' \{ return 'owner-command' \}/.test(map), 'the coordinator leaves the merge to the owner');
  eq(none['Who makes the merge call'], 'Not set. You merge with your merge command.', 'mergeCall missing');
  eq(settingsBy(Object.assign(copy(SETTINGS), { mergeCall: 'not-decided' }))['Who makes the merge call'], 'Not decided. You merge with your merge command.', 'mergeCall not decided');
  eq([none['The gaming check'], none['The test record check']], ['Not set. The check is off.', 'Not set. The check is off.'], 'the two checks');
  // Every other missing value makes no claim, so a new sentence comes here first.
  eq(Object.entries(none).filter(([, v]) => /^Not set./.test(v)).map(([k]) => k), ['Who makes the merge call', 'The gaming check', 'The test record check'], 'the sentences');
});

test('a value of a wrong form is Not known, never Not set', () => {
  const s = copy(SETTINGS);
  Object.assign(s, { gamingCheck: 'yes', laterVersionBuilderShare: '1', mergeCall: 'somebody', paidTests: {}, trustedSources: 'x', testRecord: 'on', coordinator: { lockIssue: 'one', azureRegion: 4 }, versionLimits: { patch: { mustItems: 'many' } } });
  const by = settingsBy(s);
  for (const k of ['The gaming check', 'Builder slots kept for later versions', 'Who makes the merge call', 'Paid tests', 'Trusted sources', 'The test record check',
    'Test command of the test record', 'Lock issue of the coordinator', 'Azure region of the coordinator']) { eq(by[k], 'Not known', k); }
  const v = app.versionLimitRows(repo(s)).rows[0];
  eq([v[1], v[2]], ['Not known', 'Not set'], 'a wrong limit, and one that is not there');
});

test('an empty list in the file says None: the owner wrote it', () => {
  const s = copy(SETTINGS);
  Object.assign(s, { paidTests: [], trustedSources: [], versionInWork: null });
  s.risk.layer2ScanPaths = [];
  s.release.publicRepository = null;
  s.release.laterSteps = [];
  const by = settingsBy(s);
  for (const k of ['Paid tests', 'Trusted sources', 'Version in work', 'Paths that need the security pass and your layer-2 scan', 'Public repository', 'Later release steps']) { eq(by[k], 'None', k); }
});

test('a work type with no value for on, needs or model says Not known, on every screen', () => {
  const reg = copy(REGISTRY);
  const t = reg.workTypes.find(x => x.key === 'claude-code-pc-builder');
  for (const k of ['on', 'needs', 'model', 'ownerAcceptsUnproven', 'scripts', 'agentFile', 'measuredBy']) { delete t[k]; }
  const e = repo(null, reg);
  const r = typeRow(e, t.key);
  eq([r.state, r.needs, r.model, r.accepted, r.agentFile, r.measuredBy], ['Not known', 'Not known', 'Not known', 'Not known', 'None in the registry', 'None in the registry'], 'the row');
  eq(r.scripts, [['Start', 'Not known'], ['Status', 'Not known'], ['Stop', 'Not known']], 'scripts');
  ok(text(app.typeDrawerBody(r)).includes('Start: Not known'), 'the panel says it');
  eq(app.computeRows(e, app.boardOf(e)).places.flatMap(p => p.rows).find(x => x.key === t.key).state, 'Not known', 'Compute');
  const route = app.routingRows(e).rows.find(x => x.key === t.key);
  eq([route.state, route.skipped], ['Not known', 'Routing skips it: the registry does not say that it is on.'], 'Routing');
});

test('a required value of a work type that is missing is Not known on every screen, never Off, None or a gift', () => {
  const reg = copy(REGISTRY);
  const t = reg.workTypes.find(x => x.key === 'claude-code-pc-builder');
  for (const k of Object.keys(t)) { if (!['key', 'roles', 'runsOn'].includes(k)) { delete t[k]; } }
  const e = repo(null, reg);
  e.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:' + t.key, 'round:1'];
  const board = app.boardOf(e), all = { workType: 'all', show: 'all', q: '' };
  const r = typeRow(e, t.key);
  eq([r.product, r.ci, r.limit, r.proof, r.paidBy, r.canDo], ['Not known', 'Not known', 'Not known', 'Not known', 'Not known', ['Not known']], 'the row');
  eq(app.computeRows(e, board).places.flatMap(p => p.rows).find(x => x.key === t.key).limit, 'Not known', 'Compute');
  const at = app.placesOf(board, e, all).flatMap(c => c.stations).find(s => s.key === 'type:' + t.key);
  eq(at.sub, 'Not known', 'the Live view by place');
  const st = app.liveStages(board, e, all).flatMap(s => s.stations).find(s => s.key === 'building:' + t.key);
  eq([st.limit, st.sub], ['Limit: Not known', 'Your PC. Product: Not known'], 'the Live view by stage');
  // On with no proof: the module gives it no job.
  t.on = true;
  eq(app.routingRows(repo(null, reg)).rows.find(x => x.key === t.key).skipped, 'Routing skips it: the registry does not say that it is proven.', 'Routing');
  // Only a builder has a limit, and an empty list is the owner's own.
  const rev = typeRow(e, 'claude-reviewer');
  eq([rev.limit, rev.ci], ['None', 'None'], 'a reviewer');
  eq([{ scope: 'type' }, { scope: 'shared', group: 'pc' }, null, 'x', { scope: 'shared', max: 4 }].map(l => app.limitWords(l, true)), ['Not known', 'Not known', 'Not known', 'Not known', 'At most 4 at once, shared by the group Not known'], 'limits of a wrong form');
});

test('a work type with no role or no place that the page knows still shows, with its jobs', () => {
  const reg = copy(REGISTRY);
  const t = reg.workTypes.find(x => x.key === 'claude-code-pc-builder');
  delete t.roles;
  t.runsOn = 'constructor';
  const e = repo(null, reg);
  e.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:' + t.key, 'round:1'];
  const board = app.boardOf(e);
  const g = app.workTypeRows(e, board).groups.find(x => x.rows.some(r => r.key === t.key));
  eq([g.label, g.rows[0].runsOn], ['Role: Not known', 'Not known'], 'Work types');
  eq(app.computeRows(e, board).places.find(p => p.rows.some(r => r.key === t.key)).label, 'Not known', 'Compute');
  const col = app.placesOf(board, e, { workType: 'all', show: 'all', q: '' }).find(c => c.stations.some(s => s.jobs.some(v => v.issue === 47)));
  eq(col && col.label, 'Where it runs: Not known', 'the Live view by place');
});

test('a value that every object inherits, and an object where a text goes, are Not known', () => {
  const s = copy(SETTINGS);
  s.trustedSources = [{ kind: 'constructor', login: {}, performedViaGitHubApp: null }];
  s.owners = [{}, 'contoso-owner'];
  s.paidTests = [{ name: {}, what: 'x' }];
  s.testRecord = { testCommand: ['pwsh', {}] };
  s.risk.layer2ScanPaths = [{}];
  s.ciRunners = [{}];
  const reg = copy(REGISTRY);
  const t = reg.workTypes.find(x => x.key === 'claude-code-pc-builder');
  Object.assign(t, { needs: 'constructor', proof: 'constructor', runsOn: 'toString', canDo: ['constructor', {}], product: {}, model: {}, paidBy: {}, ciRunners: [{}], measuredBy: [{}] });
  const e = repo(s, reg), by = settingsBy(s), r = typeRow(e, t.key);
  eq(by['Trusted sources'], ['Not known: Not known, with no GitHub App'], 'a source');
  eq([by['Owners'], by['Paid tests'], by['Test command of the test record']], ['Not known, contoso-owner', ['Not known: x'], 'Not known'], 'lists');
  eq([r.needs, r.proof, r.runsOn, r.product, r.model, r.paidBy, r.ci, r.measuredBy], Array(8).fill('Not known'), 'the work type');
  for (const html of [screen('settings', e), screen('routing', e), screen('work-types', e), screen('compute', e), app.typeDrawerBody(r)]) {
    ok(!/\[object|function |native code/.test(html), 'no object and no source: ' + (html.match(/.{40}(?:\[object|function |native code)/) || [''])[0]);
  }
  const j = e.jobs.find(x => x.issue === 42);
  Object.assign(j.status.document, { ciRunners: 'constructor' });
  j.status.document.review.verdict = j.status.document.security.verdict = j.status.document.ciResult.result = 'constructor';
  const v = app.boardOf(e).jobs.find(x => x.issue === 42);
  ok(v.doc, 'the status document was read');
  eq([v.review, v.security, v.ciResult], ['Not known', 'Not known', 'Not known'], 'the checks of a job');
  eq([app.runWords({ status: 'completed', conclusion: 'constructor' }), app.runWords({ status: 'constructor' })], ['Not known', 'Not known'], 'a CI result run');
  eq(app.ciRunnerWords(v, e), 'Not known', 'the CI runners of a job');
  ok(!/function |native code/.test(app.jobDrawerBody(v, e, 'overview')), 'the job panel');
});

test('Releases shows a step with a missing or wrong value, and never breaks', () => {
  const s = copy(SETTINGS);
  s.release = { laterSteps: [null, 'x', { what: {}, workflow: {}, repository: 'elsewhere', startedBy: 'constructor' }, { what: 'Copy', workflow: null, repository: 'target', startedBy: 'owner' }] };
  const words = text(screen('releases', repo(s)));
  ok(words.includes('The release workflow: Not known.'), 'step 6');
  eq(words.split('Its repository: Not known. Workflow Not known. Who starts it: Not known.').length - 1, 3, 'three steps the page cannot read: ' + words);
  ok(words.includes('You do it.'), 'the step after them');
  ok(!/\[object|undefined|function /.test(words), 'no raw value');
  s.release = { workflow: 'release.yml', laterSteps: 'x' };
  ok(text(screen('releases', repo(s))).includes('The later release steps have a form that the page does not know.'), 'a list of a wrong form');
});

test('values of the files are escaped in every new row', () => {
  const bad = '<img src=x>';
  const s = copy(SETTINGS);
  s.trustedSources = [{ kind: 'reviewer', login: bad, performedViaGitHubApp: bad }];
  s.paidTests = [{ name: bad, what: bad }];
  s.testRecord.testCommand = [bad];
  s.coordinator = { azureRegion: bad };
  s.risk.layer2ScanPaths = [bad];
  const reg = copy(REGISTRY);
  const t = reg.workTypes[0];
  Object.assign(t, { model: bad, agentFile: { path: bad, role: 'builder' }, measuredBy: [bad], scripts: { start: bad, status: bad, stop: bad } });
  const e = repo(s, reg);
  for (const html of [screen('settings', e), screen('routing', e), screen('work-types', e), app.typeDrawerBody(typeRow(e, t.key))]) { ok(!html.includes('<img'), 'no tag'); }
});

run('app-honest');
