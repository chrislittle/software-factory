/* SF-APP-DESIGN-A-1: the names of the app (docs/app-names.md).
 *
 * The owner reads the real name of each thing of GitHub, Claude and Azure, and
 * the factory's own nouns. docs/app-names.md is the one list. Its first column
 * holds wrong names, one between each pair of quotation marks. Here each of
 * them fails when it is in a word of the page's HTML, in a string literal of
 * the page's script or of data.js, or in a page that the app paints.
 *
 * A name that comes from the registry of the target is not the app's word, so
 * the names of the work types are taken out of the painted pages first
 * (SF-PRODUCT-NAMES-2 corrects them in the catalogue).
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { literalTexts } = require('./_literals');
const { liftPage, modelOf, test, eq, ok, run, REPO } = require('./_harness');

const read = file => fs.readFileSync(path.join(REPO, file), 'utf8').replace(/\r\n/g, '\n');
const PAGE = read('src/app/index.html');
const app = liftPage('src/app/index.html').app;

/* The wrong names of the table: the first cell of each row of a table whose
 * header is "Never write". */
function wrongNames(md) {
  const out = [];
  let inTable = false;
  for (const line of md.split('\n')) {
    if (!line.startsWith('|')) { inTable = false; continue; }
    const first = line.split('|')[1];
    if (first.trim() === 'Never write') { inTable = true; continue; }
    if (inTable) { out.push(...[...first.matchAll(/"([^"]+)"/g)].map(m => m[1])); }
  }
  return out;
}
const WRONG = wrongNames(read('docs/app-names.md'));
const escaped = s => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const found = text => WRONG.filter(w => new RegExp('(^|[^A-Za-z-])' + escaped(w) + '(?![A-Za-z])', 'i').test(text));
const words = html => html.replace(/<[^>]*>/g, m => ' ' + [...m.matchAll(/\b(?:aria-label|title|placeholder)="([^"]*)"/g)].map(x => x[1]).join(' ') + ' ')
  .replace(/&#39;/g, "'").replace(/&quot;/g, '"').replace(/\s+/g, ' ');

const SAMPLE = JSON.parse(read('schemas/samples/app-snapshot.json')).repositories[0];
const DEMO = JSON.parse(read('src/app/demo/demo-snapshot.json')).repositories[0];
function painted() {
  const out = [];
  for (const entry of [SAMPLE, DEMO, null]) {
    const names = entry && entry.registry && entry.registry.document ? entry.registry.document.workTypes.map(t => t.name) : [];
    for (const details of [false, true]) {
      const m = modelOf(app, entry, { details, sourceKind: 'server', paused: true, readsAgain: true });
      for (const p of global.PLACES) {
        const groups = app.groupsOf(p.key, m);
        out.push(app.navHTML(p.key, 1) + app.toolsHTML(m) + app.bandsHTML(m) + app.listHTML(groups, null, 50) + app.footHTML(m) + app.detailHTML(p.key, null, m));
        for (const r of groups.flatMap(g => g.rows)) { out.push(app.detailHTML(p.key, r.id, m)); }
      }
      for (const t of entry ? app.workTypeRows(entry, m.board).groups.flatMap(g => g.rows) : []) { out.push(app.typeHTML(t, m)); }
    }
    for (let i = 0; i < out.length; i++) { out[i] = names.reduce((s, n) => s.split(app.esc(n)).join(' '), out[i]); }
  }
  return out.map(words);
}

test('the list has its wrong names, and the check finds each of them', () => {
  ok(WRONG.length >= 40, 'the wrong names: ' + WRONG.length);
  for (const w of WRONG) {
    ok(found('Text. ' + w + ', then more.').includes(w), 'finds ' + w);
    ok(found('text ' + w.toLowerCase()).includes(w), 'in any case: ' + w);
  }
  eq(found('Standard GitHub-hosted runners, Larger GitHub-hosted runners, Self-hosted runners. Contests passed on.'), [], 'the right names, and a part of another word');
});

test('no word of the page and no string of its script is a wrong name', () => {
  const html = PAGE.replace(/<script[\s\S]*?<\/script>/gi, ' ').replace(/<style[\s\S]*?<\/style>/gi, ' ').replace(/<!--[\s\S]*?-->/g, ' ');
  eq(found(words(html)), [], 'the static page');
  const script = [...PAGE.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi)].map(m => m[1]).join('\n');
  for (const [name, js] of [['the page', script], ['data.js', read('src/app/external/data.js')]]) {
    const texts = literalTexts(js);
    ok(texts.length > 50, name + ': the scan read ' + texts.length);
    eq(texts.flatMap(t => found(words(t.text)).map(w => w + ' in ' + t.text)), [], name);
  }
});

test('no page that the app paints has a wrong name', () => {
  const pages = painted();
  ok(pages.length > 100, 'pages painted: ' + pages.length);
  ok(pages.some(p => p.includes('Your actions')) && pages.some(p => p.includes('Security pass')), 'the pages have their words');
  eq([...new Set(pages.flatMap(p => found(p).map(w => w + ': ' + p.slice(Math.max(0, p.toLowerCase().indexOf(w.toLowerCase()) - 40), p.toLowerCase().indexOf(w.toLowerCase()) + 60))))], [], 'wrong names');
});

test('the runners have the names of the settings page of GitHub, letter for letter', () => {
  eq([app.runnerWords('ubuntu-latest'), app.runnerWords('windows-latest')].map(x => x.replace(/ \(.*$/, '')), ['Standard GitHub-hosted runners', 'Standard GitHub-hosted runners'], 'a standard label');
  const all = literalTexts([...PAGE.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi)].map(m => m[1]).join('\n')).map(t => t.text).join('\n');
  for (const name of ['Standard GitHub-hosted runners', 'Self-hosted runners']) { ok(all.includes(name), name); }
  eq([...all.matchAll(/[A-Za-z-]+ (?:GitHub-hosted|hosted) runners/g)].map(m => m[0]).filter(x => !/^(?:Standard|Larger) GitHub-hosted runners$/.test(x)), [], 'no other form of the name');
});

run('app names');
