/* SF-APP-RISKY-FLOOR-1: the app shows the floor of risky paths, which always
 * need the security pass, beside the risky paths of the settings file.
 *
 * What is proven here, by running the page's own functions:
 * - the page's list is the list of tests/fixtures/risky-path-floor.json, which
 *   also holds the module's Get-SfRiskyPathFloor (Settings.Tests.ps1);
 * - Settings, Safety shows each path of the floor, with empty lists, with filled lists, and with settings that are not read;
 * - empty lists never read as "no path needs the security pass".
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { liftPage, modelOf, test, eq, ok, run, REPO } = require('./_harness');

const json = f => JSON.parse(fs.readFileSync(path.join(REPO, f), 'utf8'));
const SAMPLE = json('schemas/samples/app-snapshot.json');
const REGISTRY = json('schemas/samples/work-types.json');
const SETTINGS = json('schemas/samples/target-settings.json');
const FLOOR = json('tests/fixtures/risky-path-floor.json').paths;

const app = liftPage('src/app/index.html').app;
const copy = x => JSON.parse(JSON.stringify(x));
const text = html => html.replace(/<[^>]*>/g, ' ').replace(/&#39;/g, "'").replace(/\s+/g, ' ');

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
// SF-APP-DESIGN-A-1: a long list opens with its own button. all false: closed.
const screen = (risk, all) => app.detailHTML('settings', 'safety', modelOf(app, repo(risk), { sourceKind: 'server', values: all === false ? [] : ['The risky paths of the factory'] }));
const BUTTON = open => '<button type="button" class="link" data-a="values" data-v="The risky paths of the factory" aria-expanded="' + open + '">' + (open ? 'Show fewer' : 'Show all ' + FLOOR.length) + '<span class="sr">: The risky paths of the factory</span></button>';

/* The row of the floor, and its paths. */
const NAME = '<b>The risky paths of the factory</b>';
function floorPart(html, what) {
  const parts = html.split('<div class="set').filter(x => x.includes(NAME));
  eq(parts.length, 1, what + ': one row for the floor');
  return parts[0].split('</div></div>')[0];
}
const pathsIn = part => part.split('<div class="ctl">')[1].split('<br>');
const EMPTY = { securityPassPaths: [], layer2ScanPaths: [] };
const FILLED = { securityPassPaths: ['src/a/**'], layer2ScanPaths: ['infra/b/**'] };

test('the floor of the page is the floor of the fixture', () => {
  ok(FLOOR.length > 0, 'the fixture holds the floor');
  eq(global.RISKY_PATH_FLOOR, FLOOR, 'The floor of risky paths changed. Make RISKY_PATH_FLOOR in src/app/index.html the same list, in the same order, as "paths" in tests/fixtures/risky-path-floor.json');
});

test('Safety shows each path of the floor, whatever the settings file says', () => {
  let n = 0;
  for (const [name, risk] of [['empty lists', EMPTY], ['filled lists', FILLED], ['settings not read', undefined]]) {
    const part = floorPart(screen(risk), name), short = floorPart(screen(risk, false), name);
    eq(pathsIn(part), FLOOR.concat(BUTTON(true)), name);
    eq(pathsIn(short), FLOOR.slice(0, 3).concat(BUTTON(false)), name + ', closed: three paths, and the button counts all');
    for (const x of [part, short]) { ok(text(x).includes('A change to one of them always needs the security pass. The settings file cannot remove one.'), name + ': the words'); }
    n++;
  }
  eq(n, 3, 'every case ran');
});

/* The two rows of the settings file, for each combination of the two lists. A
 * path of the layer-2 list needs the security pass too, so an empty security
 * pass list never reads as "no path of the settings file needs it". */
const LIST = 'Paths that need the security pass A change to one of these paths needs the security pass.';
const LAYER2 = 'Paths that need the security pass and your Claude Security scan You run this scan in your Claude Code session.';
const NO_PATH = "No path in this list. The factory's own risky paths and the Claude Security scan paths always need the security pass.";
const ONLY_LAYER2 = { securityPassPaths: [], layer2ScanPaths: ['infra/b/**'] };
const ONLY_SECURITY = { securityPassPaths: ['src/a/**'], layer2ScanPaths: [] };

test('the rows of the settings file are true for each combination of the two lists', () => {
  let n = 0;
  for (const [name, risk, list, layer2] of [['both empty', EMPTY, NO_PATH, 'None'], ['both filled', FILLED, 'src/a/**', 'infra/b/**'],
    ['only the layer-2 list', ONLY_LAYER2, NO_PATH, 'infra/b/**'], ['only the security pass list', ONLY_SECURITY, 'src/a/**', 'None']]) {
    ok(text(screen(risk)).includes(LIST + ' ' + list + ' ' + LAYER2 + ' ' + layer2 + ' '), name + ': ' + text(screen(risk)));
    n++;
  }
  eq(n, 4, 'every combination ran');
});

test('a list that is missing or wrong is Not known, never an empty list', () => {
  for (const bad of [undefined, null, 'src/**']) {
    const words = text(screen({ securityPassPaths: bad, layer2ScanPaths: [] }));
    ok(words.includes(LIST + ' Not known '), String(bad));
    ok(!words.includes(NO_PATH), String(bad) + ': not an empty list');
  }
});

test('the floor adds no control to the page but the button that shows the list', () => {
  ok(!/<(?:button|input|select|textarea|a)\b/.test(floorPart(screen(EMPTY), 'the page').replace(BUTTON(true), '')), 'no other control');
});

run('app-risky-floor');
