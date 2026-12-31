/* A zero-dependency test harness for the app's JavaScript.
 *
 * WHY THIS EXISTS. In an earlier project every test of the dashboard was at
 * first a GREP - does this page contain that string. A grep catches a control
 * that was deleted; it cannot catch one that is wired wrongly, and three
 * defects of exactly that shape shipped: a key read from the wrong object
 * (undefined at run time, no error), a gate that read the first field of an
 * error and never saw the one that mattered, and a block that reported
 * hidden:true while the computed style stayed display:block.
 *
 * Reading source tells you what you meant. Only running it tells you what
 * happens.
 *
 * NO DEPENDENCIES AND NO INSTALL. Node is on the CI runner image, so this
 * costs one step. Functions are lifted out of the app's files with a regular
 * expression and evaluated - crude, and the alternative was a build step for
 * an app that has none.
 *
 * Paths are relative to the repository root (for example 'src/app/index.html').
 */
'use strict';
const fs = require('fs');
const path = require('path');

const REPO = path.join(__dirname, '..', '..');
let passed = 0;
const failures = [];

function source(file) {
  return fs.readFileSync(path.join(REPO, file), 'utf8').replace(/\r\n/g, '\n');
}

/** The text of a named function, as the file wrote it. */
function extract(file, name) {
  const src = source(file);
  // Matches `async function name(...) {` or `function name(...) {` and takes
  // everything to the closing brace at the same indentation.
  const re = new RegExp(
    `(?:^|\\n)(\\s*)(?:async\\s+)?function ${name}\\s*\\([\\s\\S]*?\\n\\1\\}`);
  const m = src.match(re);
  if (!m) { throw new Error(`could not lift ${name} from ${file}`); }
  return m[0].trim();
}

/** Lift a named function out of a file so it can be called. */
function lift(file, name) {
  const body = extract(file, name);
  const isAsync = /^async\b/.test(body);
  const anonymous = body.replace(/^(async\s+)?function\s+\w+/, isAsync ? 'async function' : 'function');
  // eslint-disable-next-line no-eval
  return eval(`(${anonymous})`);
}

/* Lift several functions into ONE scope, so the ones that call each other
 * still can. NOTE: a stand-in you set globally does not replace a function
 * lifted beside it; lift separately when you need to substitute one. */
function liftAll(file, names) {
  const bodies = names.map(n => extract(file, n)).join('\n');
  // eslint-disable-next-line no-eval
  return eval(`(function () { ${bodies}\nreturn { ${names.join(', ')} }; })()`);
}

/* The VALUE of a top-level `const NAME = ...;`, evaluated. A test that keeps
 * its own copy of a table proves the test's table, not the app's. */
function liftConst(file, name) {
  const src = source(file);
  const re = new RegExp(`(?:^|\\n)const ${name} = ([\\s\\S]*?\\n(?:\\]|\\}));`);
  const m = src.match(re);
  if (!m) { throw new Error(`could not lift const ${name} from ${file}`); }
  // eslint-disable-next-line no-eval
  return eval(`(${m[1]})`);
}

/* EVERY top-level table and function of one page, lifted into one scope
 * (SF-APP-MOCKUP-1). A screen of the app calls many small helpers; a fixed
 * list of names in each test file broke each time a helper was added. The
 * tables (each `const NAME = [` or `{` whose last line is `];` or `};`) go on
 * the global object, so the lifted functions read the page's own tables.
 * Gives { app, consts, functions }; it throws when it finds nothing. */
function liftPage(file) {
  const src = source(file);
  const consts = [...src.matchAll(/\nconst ([A-Za-z_]+) = [[{]\n?/g)].map(m => m[1]);
  const functions = [...src.matchAll(/\n(?:async )?function ([A-Za-z_]+)\(/g)].map(m => m[1]);
  if (!consts.length || !functions.length) { throw new Error(`liftPage found no table or no function in ${file}`); }
  for (const c of consts) { global[c] = liftConst(file, c); }
  return { app: liftAll(file, functions), consts, functions };
}

/* What one paint of the page gets, for one repository entry (modelNow of the
 * page, SF-APP-DESIGN-A-1): a test of a page or of the job view needs all of
 * it. extra replaces a part. */
function modelOf(app, entry, extra) {
  const board = app.boardOf(entry, null);
  return Object.assign({
    board, entry, list: null, repository: entry ? entry.repository : null, sourceKind: 'snapshot', now: Date.parse('2026-11-28T12:30:00Z'), demo: false, readsAgain: false,
    lists: { known: board.known, actions: board.known ? app.actionsOf(board) : [], problems: app.problemsOf(board, entry), activity: board.known ? app.activityOf(entry) : [] },
    paused: null, pausedAt: null, failed: null, details: false, event: null, type: null, copyFailed: null
  }, extra || {});
}

/* A TEST HAS A TIME LIMIT, AND THE FAILURE NAMES IT. A test that waits forever
 * while a timer repeats keeps node busy, so each test races a timer, and a test
 * past it fails with "did not end in N seconds". The timer is unref'd, so it
 * never keeps node running by itself. testLimit(seconds) sets it for a file. */
let testLimitMs = 60 * 1000;
function testLimit(seconds) { testLimitMs = seconds * 1000; }
// Node's own timers: a test may put a fake setTimeout on the global object to
// control the app's clock, and the limit must not run on that clock.
const nodeTimers = require('timers');
const pending = [];

function test(name, fn) {
  const run = async () => {
    const limit = testLimitMs;
    let timer = null;
    const late = new Promise((resolve, reject) => {
      timer = nodeTimers.setTimeout(() => reject(new Error(`did not end in ${limit / 1000} seconds`)), limit);
      timer.unref();
    });
    try {
      await Promise.race([Promise.resolve().then(fn), late]);
      passed++;
    } catch (e) {
      failures.push({ name, message: e && e.message ? e.message : String(e) });
    } finally {
      nodeTimers.clearTimeout(timer);
    }
  };
  run.testName = name;
  pending.push(run);
}

function eq(got, want, what) {
  const g = JSON.stringify(got), w = JSON.stringify(want);
  if (g !== w) { throw new Error(`${what || 'value'}: got ${g}, wanted ${w}`); }
}

function ok(value, what) {
  if (!value) { throw new Error(`${what || 'value'} was falsy`); }
}

/* A TEST THAT NEVER FINISHES IS A FAILURE. A test that awaits a promise that
 * never settles, with nothing else waiting, leaves node with nothing to do,
 * and node ends with exit code 0 before run() prints a word. So 'beforeExit'
 * before run() reached its end says which test and exits 1. A file that never
 * calls run() ran none of its tests, and fails the same way. */
let running = null;
let runLabel = '';
let runCalled = false;
let runEnded = false;

process.on('beforeExit', () => {
  if (runEnded) { return; }
  const total = passed + failures.length;
  if (!runCalled) {
    console.log(`\nthis file never called run(), so none of its ${pending.length} test(s) ran`);
  } else {
    console.log(`\n${runLabel}: the test "${running}" did not finish - node ran out of work while it waited (${passed}/${total} passed before it)`);
  }
  for (const f of failures) { console.log(`  FAIL  ${f.name}\n        ${f.message}`); }
  if (runCalled) { console.log(`  FAIL  ${running}\n        did not finish`); }
  process.exit(1);
});

/* Runs every test of the file. A file with no test fails: a run that read
 * nothing proves nothing. */
async function run(label) {
  runCalled = true;
  runLabel = label;
  for (const p of pending) { running = p.testName; await p(); }
  running = null;
  runEnded = true;
  const total = passed + failures.length;
  if (total === 0) {
    console.log(`\n${label}: no test ran`);
    process.exit(1);
  }
  if (failures.length) {
    console.log(`\n${label}: ${passed}/${total} passed, ${failures.length} FAILED`);
    for (const f of failures) { console.log(`  FAIL  ${f.name}\n        ${f.message}`); }
    process.exit(1);
  }
  console.log(`${label}: ${passed}/${total} passed`);
}

module.exports = {
  modelOf, extract, lift, liftAll, liftConst, liftPage, test, testLimit, eq, ok, run, REPO };
