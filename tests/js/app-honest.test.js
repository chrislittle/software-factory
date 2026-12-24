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

test('a field of the registry that nothing uses is marked, and paidBy has no reader in the module', () => {
  // The status document of a job has a ciRunners of its own, so a scan cannot
  // tell its readers from a reader of the registry's: the list is by hand.
  eq(TYPE_FIELDS.filter(f => app.notUsedYet('registry', f)).sort(), ['ciRunners', 'paidBy'], 'the marked fields');
  eq(moduleCode().filter(x => /\bpaidBy\b/.test(x.code)).map(x => x.name), [], 'files that name paidBy');
  const panel = app.typeDrawerBody(typeRow(repo(), 'claude-code-pc-builder'));
  for (const f of ['ciRunners', 'paidBy']) {
    const at = panel.indexOf('<span class="fld">' + f + '</span>');
    ok(panel.slice(at, panel.indexOf('</dd>', at)).includes(NOT_USED), f + ' in the work type panel');
  }
});

test('the Model column, the work type panel and the job panel say that the factory does not use the model', () => {
  const e = repo();
  e.jobs.find(j => j.issue === 47).labels = ['factory:building', 'worker:claude-code-pc-builder', 'round:1'];
  const types = screen('work-types', e);
  const head = types.match(/<th scope="col">Model<br><span class="thn">([^<]*)<\/span><\/th>/);
  ok(head, 'the Model column has a note');
  eq(head[1], NOT_USED + ' to start a worker', 'the note of the column');
  const panel = app.typeDrawerBody(typeRow(e, 'claude-code-pc-builder'));
  ok(new RegExp('<dd>Claude Opus 5\\.5<br><span class="note">' + NOT_USED + ' to start a worker\\. The tool uses the model that is set in the tool\\.</span></dd>').test(panel), 'the work type panel');
  const board = app.boardOf(e);
  const job = app.jobDrawerBody(board.jobs.find(v => v.issue === 47), e, 'overview');
  ok(job.includes('<dt>Builder</dt><dd>Claude Code builder on the PC</dd>'), 'the builder has no model behind its name');
  ok(job.includes('<dt>Model</dt><dd>Claude Opus 5.5<br><span class="note">' + NOT_USED + ' to start a worker.'), 'the model of the job says it');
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
  ok(html.includes('<dt>Model</dt><dd>Not known</dd>'), 'the model');
  ok(!text(html).includes(HOW), 'no file note for a value that was not read');
});

test('no model text says that a measured model is still to be measured', () => {
  for (const [name, reg] of [['catalogue', CATALOG], ['sample', REGISTRY], ['Copilot sample', json('schemas/samples/work-types.copilot-only.json')], ['demo', DEMO.repositories[0].registry.document]]) {
    const cli = reg.workTypes.filter(t => /^copilot-cli-/.test(t.key));
    ok(cli.length >= 3, name + ' has the Copilot CLI entries');
    eq(reg.workTypes.filter(t => /to be measured/i.test(t.model)).map(t => t.key), [], name);
    eq([...new Set(cli.map(t => t.model))], ['The model set in GitHub Copilot CLI, or fixed by an organization setting'], name + ' says what SF-COPILOT-CLI-1 measured');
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
  ok(text(html).includes('No setting takes a path away from the factory\'s own risky paths.'), 'the floor of the factory');
});

// ---- missing or wrong values --------------------------------------------------------------

test('a required setting that is missing is Not known, never None or a default', () => {
  const by = settingsBy({ schemaVersion: 9 });
  for (const k of ['The factory merges by itself', 'Control issue', 'Owners', 'Version in work', 'Release workflow', 'CI runners', 'Paths that need the security pass',
    'Paths that need your layer-2 scan', 'Trusted sources', 'Paid tests', 'Spend limit: Azure, US dollars a month']) { eq(by[k], 'Not known', k); }
  for (const k of ['Public repository', 'Later release steps', 'Builder slots kept for later versions', 'Lock issue of the coordinator', 'Azure region of the coordinator',
    'Paths that need no test record', 'Test command of the test record', 'Test files of the test record']) { ok(/^Not set/.test(by[k]), k + ': ' + by[k]); }
  eq(by['Who makes the merge call'], 'Not set. No part makes the merge call.', 'merge call');
  eq(by['The gaming check'], 'Not set. The check is off.', 'gaming check');
  eq(by['The test record check'], 'Not set. The check is off.', 'test record');
  eq(app.versionFacts(repo({ schemaVersion: 9 })).inWork, 'Not known', 'version in work');
  ok(!text(screen('routing', repo({ schemaVersion: 9 }))).match(/security pass (?:Field[^.]*)?None/), 'Routing does not say None');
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
  for (const k of ['Paid tests', 'Trusted sources', 'Version in work', 'Paths that need your layer-2 scan', 'Public repository', 'Later release steps']) { eq(by[k], 'None', k); }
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
