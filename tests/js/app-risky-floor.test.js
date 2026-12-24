/* SF-APP-RISKY-FLOOR-1: the app shows the floor of risky paths, which always
 * need the security pass, beside the risky paths of the settings file.
 *
 * What is proven here, by running the page's own functions:
 * - the page's list is the list of tests/fixtures/risky-path-floor.json, which
 *   also holds the module's Get-SfRiskyPathFloor (Settings.Tests.ps1);
 * - the Settings and the Routing rules screens show each path of the floor,
 *   with empty lists, with filled lists, and with settings that are not read;
 * - empty lists never read as "no path needs the security pass".
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, test, eq, ok, run, REPO } = require('./_harness');

const json = f => JSON.parse(fs.readFileSync(path.join(REPO, f), 'utf8'));
const SAMPLE = json('schemas/samples/app-snapshot.json');
const REGISTRY = json('schemas/samples/work-types.json');
const SETTINGS = json('schemas/samples/target-settings.json');
const FLOOR = json('tests/fixtures/risky-path-floor.json').paths;

const app = liftPage('src/app/index.html').app;
const copy = x => JSON.parse(JSON.stringify(x));
const text = html => html.replace(/<[^>]*>/g, ' ').replace(/&#39;/g, "'").replace(/\s+/g, ' ');
const tagsIn = html => [...html.matchAll(/<span class="tag">([^<]*)<\/span>/g)].map(m => m[1]);

/* The sample's first repository with the given risk of the settings file.
 * With no argument, the settings file is not read. */
function repo(risk) {
  const e = copy(SAMPLE.repositories[0]);
  const read = { result: 'ok', readAt: '2026-12-24T12:00:06Z', reason: null };
  e.reads.registry = copy(read);
  e.registry = { result: 'ok', document: copy(REGISTRY), reason: null };
  if (risk === undefined) {
    e.reads.settings = { result: 'not-known', readAt: read.readAt, reason: 'GitHub did not answer.' };
    e.settings = { result: 'not-known', document: null, reason: 'GitHub did not answer.' };
    return e;
  }
  e.reads.settings = copy(read);
  e.settings = { result: 'ok', document: Object.assign(copy(SETTINGS), { risk }), reason: null };
  return e;
}
const SCREENS = ['settings', 'routing'];
const screen = (key, risk) => app.screenHTML(key, { entry: repo(risk), board: app.boardOf(repo(risk)), lists: { known: true, actions: [], problems: [], activity: [] }, sourceKind: 'server', list: null });

/* The part of a screen under the heading of the floor, up to the next h2. */
function floorPart(html, key) {
  const parts = html.split('<h2 class="sec">').filter(x => x.startsWith('The factory&#39;s own risky paths</h2>') || x.startsWith("The factory's own risky paths</h2>"));
  eq(parts.length, 1, key + ': one heading for the floor');
  return parts[0];
}
const EMPTY = { securityPassPaths: [], layer2ScanPaths: [] };
const FILLED = { securityPassPaths: ['src/a/**'], layer2ScanPaths: ['infra/b/**'] };

test('the floor of the page is the floor of the fixture', () => {
  ok(FLOOR.length > 0, 'the fixture holds the floor');
  eq(global.RISKY_PATH_FLOOR, FLOOR, 'The floor of risky paths changed. Make RISKY_PATH_FLOOR in src/app/index.html the same list, in the same order, as "paths" in tests/fixtures/risky-path-floor.json');
});

test('both screens show each path of the floor, whatever the settings file says', () => {
  let n = 0;
  for (const key of SCREENS) {
    for (const [name, risk] of [['empty lists', EMPTY], ['filled lists', FILLED], ['settings not read', undefined]]) {
      const part = floorPart(screen(key, risk), key + ', ' + name);
      eq(tagsIn(part), FLOOR, key + ', ' + name);
      ok(text(part).includes('A change to one of these paths always needs the security pass. The settings file cannot remove one of them.'), key + ', ' + name + ': the words');
      n++;
    }
  }
  eq(n, 6, 'every case ran');
});

/* The two rows of the settings file, for each combination of the two lists. A
 * path of the layer-2 list needs the security pass too, so an empty security
 * pass list never reads as "no path of the settings file needs it". */
const LIST = 'Security pass list of the settings file';
const LAYER2 = 'Paths that need the security pass and your layer-2 scan';
const NO_PATH = "No path in this list. The factory's own risky paths and the layer-2 scan paths always need the security pass.";
const ONLY_LAYER2 = { securityPassPaths: [], layer2ScanPaths: ['infra/b/**'] };
const ONLY_SECURITY = { securityPassPaths: ['src/a/**'], layer2ScanPaths: [] };

test('the rows of the settings file are true for each combination of the two lists, on both screens', () => {
  let n = 0;
  for (const [name, risk, list, layer2] of [['both empty', EMPTY, NO_PATH, 'None'], ['both filled', FILLED, 'src/a/**', 'infra/b/**'],
    ['only the layer-2 list', ONLY_LAYER2, NO_PATH, 'infra/b/**'], ['only the security pass list', ONLY_SECURITY, 'src/a/**', 'None']]) {
    ok(text(screen('settings', risk)).includes(LIST + ' risk.securityPassPaths ' + list + ' ' + LAYER2 + ' risk.layer2ScanPaths ' + layer2 + ' '), 'Settings, ' + name);
    ok(text(screen('routing', risk)).includes(LIST + ' ' + list + ' ' + LAYER2 + ' ' + layer2 + ' '), 'Routing rules, ' + name);
    n++;
  }
  eq(n, 4, 'every combination ran');
});

test('a list that is missing or wrong is Not known on both screens, never an empty list', () => {
  for (const bad of [undefined, null, 'src/**']) {
    const risk = { securityPassPaths: bad, layer2ScanPaths: [] };
    ok(text(screen('settings', risk)).includes(LIST + ' risk.securityPassPaths Not known '), 'Settings, ' + String(bad));
    ok(text(screen('routing', risk)).includes(LIST + ' Not known '), 'Routing rules, ' + String(bad));
    for (const key of SCREENS) { ok(!text(screen(key, risk)).includes(NO_PATH), key + ', ' + String(bad) + ': not an empty list'); }
  }
});

test('Routing rules shows the floor and the lists when the registry is not read', () => {
  const e = repo(FILLED);
  e.reads.registry = { result: 'not-known', readAt: '2026-12-24T12:00:06Z', reason: 'GitHub did not answer.' };
  e.registry = { result: 'not-known', document: null, reason: 'GitHub did not answer.' };
  ok(!app.routingRows(e).known, 'the registry is not read');
  const html = app.sRouting({ entry: e });
  eq(tagsIn(floorPart(html, 'routing')), FLOOR, 'the floor');
  ok(text(html).includes(LIST + ' src/a/** ' + LAYER2 + ' infra/b/** '), 'the lists');
});

test('the floor adds no control to a screen', () => {
  for (const key of SCREENS) { ok(!/<(?:button|input|select|textarea|a)\b/.test(floorPart(screen(key, EMPTY), key)), key); }
});

run('app-risky-floor');
