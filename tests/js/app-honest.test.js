/* SF-APP-HONEST-1: each page says which file holds a value and how the
 * owner changes it, and each value says when no code of the factory uses it yet.
 *
 * What is proven here, by running the page's own functions:
 * - every field of the two schemas (target-settings and work-types) changes the
 *   text of a page or of the opened work type, so a new field cannot stay
 *   hidden; and no page names a field (SF-APP-DESIGN-A-1, the owner's
 *   decision of 2026-12-31: a field name says nothing to him);
 * - every page that shows such a value names its file and how to change it;
 * - the model says "Not used by the factory yet to start a worker";
 * - NOT_USED_YET is held to the module's source, both ways: a marked setting
 *   has no reader there, and a setting with no reader is marked;
 * - a value that is missing or has a wrong form is Not known, or "Not set"
 *   for a field the file may leave out, never a default.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, modelOf: fullModel, test, eq, ok, run, REPO } = require('./_harness');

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
/* A page of the app, or a part of Settings, or a job with its details. */
const modelOf = (entry, extra) => fullModel(app, entry, Object.assign({ sourceKind: 'server', details: true }, extra));
// Appearance holds a choice of this browser, and no value of a file.
const PARTS_OF_SETTINGS = global.SETTING_PARTS.map(p => p.key).filter(k => k !== 'appearance');
const screen = (key, entry, extra) => (PARTS_OF_SETTINGS.includes(key) ? app.detailHTML('settings', key, modelOf(entry || repo(), extra)) : app.detailHTML(key, null, modelOf(entry || repo(), extra)));
const typeOf = (entry, key) => app.typeHTML(typeRow(entry, key), modelOf(entry));
const text = html => html.replace(/<[^>]*>/g, ' ').replace(/&#39;/g, "'").replace(/\s+/g, ' ');
/* The field names that a text holds: a field with a dot or with a capital in it
 * is no word of a sentence. */
const fieldsIn = html => { const words = new Set(text(html).split(/[^A-Za-z0-9.]+/)); return SETTING_FIELDS.concat(TYPE_FIELDS, 'testRecord').filter(f => /[.A-Z]/.test(f) && words.has(f)); };
/* Another value of the same kind, for a field of a file. */
const OTHER = { mergeCall: 'owner-command', 'complexity.simple.runsOn': ['azure-functions'], 'complexity.complex.runsOn': ['azure-functions'], trustedSources: [{ kind: 'reviewer', login: 'contoso-changed', performedViaGitHubApp: null }], paidTests: [{ name: 'changed', what: 'x' }],
  'release.laterSteps': [{ what: 'Changed', workflow: null, repository: 'target', startedBy: 'owner' }], roles: ['decider'], canDo: ['local-suite'], limit: { scope: 'shared', group: 'changed', max: 7 },
  needs: 'none', proof: 'not-built', agentFile: { path: 'changed.md', role: 'builder' }, scripts: { start: 'changed.ps1', status: null, stop: null }, runsOn: 'azure-functions' };
function other(field, now) {
  const x = OTHER[field];
  if (x !== undefined && JSON.stringify(x) !== JSON.stringify(now)) { return x; }
  return typeof now === 'boolean' ? !now : Number.isInteger(now) ? now + 7 : Array.isArray(now) ? ['changed'] : now === null || now === undefined ? 7 : 'changed';
}
/* The document with another value in one field, at a path with dots. */
function withOther(doc, field) {
  const d = copy(doc), keys = field.split('.'), last = keys.pop();
  const at = keys.reduce((x, k) => (x[k] = x[k] || {}), d);
  at[last] = other(field, at[last]);
  return d;
}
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

test('every setting of the settings schema changes the text of a screen, and no screen names a field', () => {
  ok(SETTING_FIELDS.length > 30 && SETTING_FIELDS.includes('risk.layer2ScanPaths'), 'the walk read the schema: ' + SETTING_FIELDS.length);
  const all = s => PARTS_OF_SETTINGS.concat('releases').map(k => text(screen(k, repo(s)))).join(' ');
  const now = all(SETTINGS);
  eq(SETTING_FIELDS.filter(f => all(withOther(SETTINGS, f)) === now), [], 'settings that no screen shows');
  eq(fieldsIn('<p>risk.layer2ScanPaths, gamingCheck and owners.</p>'), ['risk.layer2ScanPaths', 'gamingCheck'], 'the check of the names finds a planted one');
  eq(fieldsIn(now), [], 'field names on a screen');
  eq(['jobs', 'backlog', 'history'].flatMap(k => fieldsIn(screen(k))), [], 'field names on another page');
});

test('every field of a work type changes the text of the opened work type, and it names no field', () => {
  ok(TYPE_FIELDS.length > 15, 'the schema was read');
  const at = REGISTRY.workTypes.findIndex(t => t.key === 'claude-code-pc-builder');
  const shown = f => {
    const reg = copy(REGISTRY);
    if (f) { reg.workTypes[at] = withOther(reg.workTypes[at], f); }
    return text(typeOf(repo(null, reg), reg.workTypes[at].key));
  };
  eq(TYPE_FIELDS.filter(f => shown(f) === shown(null)), [], 'fields the panel does not show');
  eq(fieldsIn(shown(null)), [], 'field names in the panel');
});

/* SF-WORKER-TIME-LIMIT-1 (design section 14.3): the panel shows the time
 * limit of one run, and never reads a missing one as "no limit". */
test('the opened work type shows the time limit of one run, or Not known', () => {
  const words = (key, change) => {
    const e = JSON.parse(JSON.stringify(repo()));
    change(e.registry.document.workTypes.find(t => t.key === key));
    return text(typeOf(e, key));
  };
  ok(words('claude-reviewer', t => { t.timeLimitMinutes = 90; }).includes('90 minutes for one run'), 'the value of the registry');
  for (const bad of [undefined, null, 0, 1.5, '90']) {
    const w = words('claude-reviewer', t => { if (bad === undefined) { delete t.timeLimitMinutes; } else { t.timeLimitMinutes = bad; } });
    ok(/Time limit\s*Not known/.test(w), 'Not known for ' + JSON.stringify(bad));
  }
  ok(words('routine-decider', () => {}).includes('None: it gets no start record'), 'an entry with no start record');
});

test('each page that shows a value of a file names the file and how to change it, in both views', () => {
  const S = '.factory/settings.json', R = '.factory/work-types.json';
  const want = { 'work-types': [R], rules: [R, S, S], merge: [S], safety: [S], 'spend-limits': [S], 'ci-runners': [S], connections: [S], releases: [S], repository: [], pause: [] };
  eq(Object.keys(want).sort(), PARTS_OF_SETTINGS.concat('releases').sort(), 'every part of Settings, and Releases');
  for (const details of [false, true]) {
    for (const [key, files] of Object.entries(want)) {
      const words = text(screen(key, null, { details }));
      eq([...words.matchAll(/The file (\S+) in the repository holds these values\./g)].map(m => m[1]).sort(), files.slice().sort(), key + ' names its files');
      eq(words.split(HOW).length - 1, files.length, key + ' says how to change each file');
    }
  }
  for (const key of ['jobs', 'backlog', 'history']) { ok(!text(screen(key)).includes(HOW), key + ' shows no such value'); }
  // With no settings file there is no value, so no line about one.
  const none = repo();
  none.settings = { result: 'none', document: null, reason: null };
  ok(!text(screen('merge', none)).includes(HOW), 'a file that is not there');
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
  // A value that is not set and that nothing uses has no row (SF-APP-DESIGN-A-1).
  eq(typeOf(repo(), 'claude-code-pc-builder').includes('<dt>Probes</dt>'), false, 'no probe in the registry');
  const full = copy(REGISTRY);
  full.workTypes.find(t => t.key === 'claude-code-pc-builder').measuredBy = ['SF-X-1'];
  const panel = typeOf(repo(null, full), 'claude-code-pc-builder');
  const words = { product: 'Product', ciRunners: 'CI runners', paidBy: 'Paid by', measuredBy: 'Probes', model: 'Model' };
  for (const f of unread) {
    const at = panel.indexOf('<dt>' + words[f] + '</dt>');
    ok(at > 0 && panel.slice(at, panel.indexOf('</dd>', at)).includes(NOT_USED), f + ' in the opened work type');
  }
  // The item that tracks these fields names each one.
  const item = fs.readFileSync(path.join(REPO, 'docs/backlog/sf-settings-unused-1-settings-that-no-part-uses.md'), 'utf8');
  eq(unread.filter(f => !item.includes('| registry | `' + f + '` |')), [], 'fields the item does not name');
});

test('Work types and the opened work type say that the factory does not use the model, and a job names its model', () => {
  const e = repo();
  e.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  ok(text(screen('work-types', e, { details: false })).includes('The model: ' + NOT_USED.replace('Not', 'not') + ' to start a worker.'), 'Work types, in the simple view');
  ok(new RegExp('<dd>Claude Opus 5\\.6<br>' + NOT_USED + ' to start a worker\\. The tool uses the model that is set in the tool\\.').test(typeOf(e, 'claude-code-pc-builder')), 'the opened work type');
  const job = app.detailHTML('jobs', '47', modelOf(e));
  ok(job.includes('<dt>Builder</dt><dd>Claude Code builder on the PC</dd>'), 'the builder has no model behind its name');
  ok(job.includes('<dt>Model asked for</dt><dd>Claude Opus 5.6</dd>') && job.includes('<dt>Model used</dt><dd>Not known</dd>'), 'the model of the job');
  // SF-APP-DESIGN-A-1, the owner's decision of 2026-12-31: Settings says it, a job does not.
  ok(!job.includes('.factory/work-types.json'), 'no paragraph about the file in a job');
});

test('a job whose work type is not known shows its model as Not known, with no claim about a file', () => {
  const e = repo();
  const j = e.jobs.find(x => x.issue === 47);
  j.labels = ['factory:building', 'round:1'];
  j.status = { result: 'none', document: null, reason: null, commentLink: null, updatedAt: null };
  const html = app.detailHTML('jobs', '47', modelOf(e));
  ok(html.includes('<dt>Model asked for</dt><dd>Not known</dd>') && html.includes('<dt>Model used</dt><dd>Not known</dd>'), 'the model');
  ok(!html.includes('.factory/work-types.json'), 'no file for a value that was not read');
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

test('the pages say it beside each value that nothing uses', () => {
  const set = copy(SETTINGS);
  set.coordinator = { lockIssue: 12, azureRegion: 'eastus2' };
  const rows = PARTS_OF_SETTINGS.concat('releases').flatMap(k => screen(k, repo(set)).split('<div class="set').slice(1));
  const label = Object.fromEntries(app.settingsRows(repo()).rows.map(([name, , field]) => [field, name]));
  const row = f => rows.find(r => r.includes('<b>' + label[f] + '</b>')) || '';
  for (const f of ['spendLimits.azureUsdPerMonth', 'laterVersionBuilderShare', 'paidTests', 'ciRunners', 'release.workflow', 'coordinator.azureRegion']) {
    ok(row(f).includes(NOT_USED), f + ' is marked');
  }
  for (const f of ['owners', 'controlIssue', 'trustedSources', 'versionInWork', 'coordinator.lockIssue', 'gamingCheck']) { ok(row(f) && !row(f).split('</div></div>')[0].includes(NOT_USED), f + ' is not marked'); }
  // SF-DECIDER-WORKFLOW-1: one rule reads this limit, and nothing counts the
  // spend. So the row says neither "not used" nor nothing.
  ok(!row('spendLimits.claudeApiUsdPerMonth').includes(NOT_USED), 'the Claude API limit is not marked');
  ok(text(row('spendLimits.claudeApiUsdPerMonth')).includes('With 0, the decider starts no model with an API key. Nothing counts the spend yet.'), 'the Claude API limit says what reads it');
  eq(rows.filter(r => r.includes('Nothing counts the spend yet.')).length, 1, 'only that row says it');
  const marks = key => text(screen(key, repo(set))).split(NOT_USED).length - 1;
  for (const key of ['spend-limits', 'ci-runners', 'connections', 'releases', 'rules']) { ok(marks(key) > 0, key + ' has marks'); }
  const rules = text(screen('rules'));
  ok(rules.includes('The limits of one version. ' + NOT_USED + '.'), 'the version limits');
  ok(!rules.includes('never filled past a limit'), 'the old claim is gone');
  const rel = text(screen('releases'));
  ok(rel.includes('The factory starts no release step yet.'), 'Releases');
  ok(!rel.includes(' The factory starts it.'), 'no step claims that the factory starts it');
});

// ---- the rows of Settings --------------------------------------------------------

test('Settings shows the trusted sources, the paid tests, the lock issue, the Azure region and the checks', () => {
  const s = copy(SETTINGS);
  s.trustedSources = [{ kind: 'coordinator', login: 'contoso-owner', performedViaGitHubApp: 'claude' }, { kind: 'layer2ScanRecord', login: 'contoso-deputy', performedViaGitHubApp: null }];
  s.coordinator = { lockIssue: 12, azureRegion: 'eastus2' };
  s.controlIssue = 3;
  const by = settingsBy(s);
  eq(by['Trusted sources'], ['The coordinator: contoso-owner, through the GitHub App claude', 'The Claude Security scan record: contoso-deputy, with no GitHub App'], 'one line for each source');
  eq(by['Paid tests'], ['paid-service-check: ' + SETTINGS.paidTests[0].what], 'paid tests');
  eq(by['Lock issue of the coordinator'], '#12', 'lock issue, not the control issue');
  eq(by['Azure region of the coordinator'], 'eastus2', 'region');
  eq(by['The gaming check'], 'On', 'gaming check');
  eq(by['Paths that need no test record'], 'docs/**', 'test record paths');
  eq(by['Test command of the test record'], SETTINGS.testRecord.testCommand.join(' '), 'test command');
  eq(by['Test files of the test record'], 'tests/**/*.Tests.ps1', 'test files');
  const html = screen('safety', repo(s));
  ok(html.includes('contoso-deputy, with no GitHub App'), 'the page shows the rows');
});

test('each kind of trusted source, need and role of an agent file of the schemas has its words', () => {
  const kinds = SETTINGS_SCHEMA.properties.trustedSources.items.properties.kind.enum;
  eq(Object.keys(global.SOURCE_KIND_WORDS).sort(), kinds.slice().sort(), 'kinds');
  eq(Object.keys(global.NEEDS_WORDS).sort(), TYPE_SCHEMA.$defs.workType.properties.needs.enum.slice().sort(), 'needs');
  const s = copy(SETTINGS);
  s.trustedSources = [{ kind: 'stranger', login: 'contoso-x' }];
  eq(settingsBy(s)['Trusted sources'], ['Not known: contoso-x, GitHub App: Not known'], 'a kind and an App the page cannot read');
});

test('the opened work type shows what the entry needs, its agent file, its probes, its scripts and your choice', () => {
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
  const body = typeOf(e, pc.key);
  for (const w of ['Claude Code or a Claude plan', '.claude/agents/factory-builder.md', '.factory/work-types/claude-code-pc-builder/stop.ps1']) { ok(body.includes(w), 'the page shows ' + w); }
});

test('Safety shows the paths that need your Claude Security scan, apart from the security pass paths', () => {
  const s = copy(SETTINGS);
  s.risk = { securityPassPaths: ['src/a/**'], layer2ScanPaths: ['infra/b/**'] };
  const html = screen('safety', repo(s));
  const at = html.indexOf('Claude Security scan</b>');
  ok(at > 0, 'the row');
  ok(html.indexOf('src/a/**') < at && html.indexOf('infra/b/**') > at, 'each list is in its own row');
});

// ---- missing or wrong values --------------------------------------------------------------

test('a required setting that is missing is Not known, never None or a default', () => {
  const by = settingsBy({ schemaVersion: 9 });
  for (const k of ['Who merges', 'Control issue', 'Owners', 'Version in work', 'Release workflow', 'Runners for CI', 'Paths that need the security pass',
    'Paths that need the security pass and your Claude Security scan', 'Trusted sources', 'Paid tests', 'Azure: cost limit each month']) { eq(by[k], 'Not known', k); }
  for (const k of ['Public repository', 'Later release steps', 'Builder slots kept for later versions', 'Lock issue of the coordinator', 'Azure region of the coordinator',
    'Paths that need no test record', 'Test command of the test record', 'Test files of the test record']) { ok(/^Not set/.test(by[k]), k + ': ' + by[k]); }
  eq(app.versionFacts(repo({ schemaVersion: 9 })).inWork, 'Not known', 'version in work');
  ok(!text(screen('safety', repo({ schemaVersion: 9 }))).match(/None|No path/), 'Safety does not say None');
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
  for (const k of ['Paid tests', 'Trusted sources', 'Version in work', 'Paths that need the security pass and your Claude Security scan', 'Public repository', 'Later release steps']) { eq(by[k], 'None', k); }
});

test('a work type with no value for on, needs or model says Not known, on every page', () => {
  const reg = copy(REGISTRY);
  const t = reg.workTypes.find(x => x.key === 'claude-code-pc-builder');
  for (const k of ['on', 'needs', 'model', 'ownerAcceptsUnproven', 'scripts', 'agentFile', 'measuredBy']) { delete t[k]; }
  const e = repo(null, reg);
  const r = typeRow(e, t.key);
  eq([r.state, r.needs, r.model, r.accepted, r.agentFile, r.measuredBy], ['Not known', 'Not known', 'Not known', 'Not known', 'None in the registry', 'None in the registry'], 'the row');
  eq(r.scripts, [['Start', 'Not known'], ['Status', 'Not known'], ['Stop', 'Not known']], 'scripts');
  ok(text(typeOf(e, t.key)).includes('Start: Not known'), 'the opened work type says it');
  const line = screen('work-types', e, { details: false }).split('data-v="' + t.key + '"')[1].split('</tr>')[0];
  ok(line.endsWith('<td>Not known</td><td>Not known</td><td>' + r.proof + '</td>'), 'the table: ' + line);
  const route = app.routingRows(e).rows.find(x => x.key === t.key);
  eq([route.state, route.skipped], ['Not known', 'Routing skips it: the registry does not say that it is on.'], 'Routing');
});

test('a required value of a work type that is missing is Not known on every page, never Off, None or a gift', () => {
  const reg = copy(REGISTRY);
  const t = reg.workTypes.find(x => x.key === 'claude-code-pc-builder');
  for (const k of Object.keys(t)) { if (!['key', 'roles', 'runsOn'].includes(k)) { delete t[k]; } }
  const e = repo(null, reg);
  e.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:' + t.key, 'round:1'];
  const r = typeRow(e, t.key);
  eq([r.product, r.ci, r.limit, r.proof, r.paidBy, r.canDo], ['Not known', 'Not known', 'Not known', 'Not known', 'Not known', ['Not known']], 'the row');
  const words = text(typeOf(e, t.key));
  for (const w of ['Product Not known', 'CI runners Not known', 'Limit Not known', 'Slots in use Not known', 'State Not known', 'Proof Not known', 'Paid by Not known']) { ok(words.includes(w), w + ': ' + words); }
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
  ok(text(screen('work-types', e)).includes('Role: Not known'), 'the page has its table');
  e.jobs.find(j => j.issue === 47).events = [];
  ok(app.jobsGroups(modelOf(e)).some(x => x.key === 'work' && x.rows.some(r => r.id === '47')), 'its job is in the list');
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
  eq([by['Owners'], by['Paid tests'], by['Test command of the test record']], [['Not known', 'contoso-owner'], ['Not known: x'], 'Not known'], 'lists');
  eq([r.needs, r.proof, r.runsOn, r.product, r.model, r.paidBy, r.ci, r.measuredBy], Array(8).fill('Not known'), 'the work type');
  for (const html of PARTS_OF_SETTINGS.map(k => screen(k, e)).concat(typeOf(e, t.key))) {
    ok(!/\[object|function |native code/.test(html), 'no object and no source: ' + (html.match(/.{40}(?:\[object|function |native code)/) || [''])[0]);
  }
  const j = e.jobs.find(x => x.issue === 42);
  // A run on the head goes before the status: here only the status speaks.
  e.pullRequests.forEach(x => { x.ciResultRuns = []; });
  Object.assign(j.status.document, { ciRunners: 'constructor' });
  j.status.document.review.verdict = j.status.document.security.verdict = j.status.document.ciResult.result = 'constructor';
  const v = app.boardOf(e).jobs.find(x => x.issue === 42);
  ok(v.doc, 'the status document was read');
  eq([v.review, v.security, v.ciResult], ['Not known', 'Not known', 'Not known'], 'the checks of a job');
  eq([app.runWords({ status: 'completed', conclusion: 'constructor' }), app.runWords({ status: 'constructor' })], ['Not known', 'Not known'], 'a CI result run');
  eq(app.ciRunnerWords(v, e), 'Not known', 'the CI runners of a job');
  ok(!/function |native code/.test(app.jobPage(v, modelOf(e))), 'the job view');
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
  ok(/Later release steps Not used by the factory yet\. Not known/.test(text(screen('releases', repo(s)))), 'a list of a wrong form: ' + text(screen('releases', repo(s))));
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
  for (const html of PARTS_OF_SETTINGS.map(k => screen(k, e)).concat(screen('releases', e), typeOf(e, t.key))) { ok(!html.includes('<img'), 'no tag'); }
});

run('app-honest');
