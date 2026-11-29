/* The harness is what every app test stands on, so it is tested itself: a
 * lift must run the file's real function, and a failing or empty test file
 * must make node exit 1, or every app test could pass while proving nothing. */
'use strict';
const { lift, liftAll, liftConst, liftPage, test, eq, ok, run, REPO } = require('./_harness');
const { spawnSync } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');

const PAGE = 'tests/js/fixtures/sample-page.html';

test('lift runs the function the page wrote', () => {
  const labelFor = lift(PAGE, 'labelFor');
  const labels = liftConst(PAGE, 'LABELS');
  eq(labelFor('ready', labels), 'Ready', 'a state with a label');
  eq(labelFor('anything', labels), 'Not known', 'a state with no label');
});

test('liftAll keeps functions that call each other in one scope', () => {
  const fns = liftAll(PAGE, ['labelFor', 'twice']);
  eq(fns.twice('x'), 'Not known Not known', 'twice through labelFor');
});

test('liftConst gives the table the page holds, not a copy', () => {
  eq(liftConst(PAGE, 'LABELS'), { ready: 'Ready', review: 'Review' }, 'LABELS');
});

test('lift keeps an async function async', async () => {
  const later = lift(PAGE, 'later');
  eq(await later(21), 42, 'later(21)');
});

test('liftPage lifts every table and every function of a page into one scope', async () => {
  const lifted = liftPage(PAGE);
  eq(lifted.consts, ['LABELS'], 'the tables');
  eq(lifted.functions, ['labelFor', 'later', 'twice'], 'the functions');
  eq(global.LABELS, { ready: 'Ready', review: 'Review' }, 'a table on the global object');
  eq(lifted.app.twice('x'), 'Not known Not known', 'functions call each other');
  eq(lifted.app.labelFor('ready', global.LABELS), 'Ready', 'and read the lifted table');
  eq(await lifted.app.later(2), 4, 'an async function stays async');
});

test('liftPage refuses a file with no table or no function', () => {
  let message = '';
  try { liftPage('tests/fixtures/factory-words.json'); } catch (e) { message = e.message; }
  ok(/liftPage found no table or no function/.test(message), 'the refusal names what it did not find');
});

test('lift refuses a function the page does not have', () => {
  let message = '';
  try { lift(PAGE, 'notThere'); } catch (e) { message = e.message; }
  ok(/could not lift notThere/.test(message), 'the refusal names the function');
});

// Runs a small test file in its own node process and gives back its exit code.
function exitCodeOf(body) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'sf-harness-'));
  const file = path.join(dir, 'probe.test.js');
  const harness = JSON.stringify(path.join(REPO, 'tests', 'js', '_harness.js'));
  fs.writeFileSync(file, `const h = require(${harness});\n${body}\n`);
  try {
    return spawnSync(process.execPath, [file], { encoding: 'utf8' }).status;
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

test('a file with a failing test exits 1', () => {
  eq(exitCodeOf("h.test('fails', () => h.eq(1, 2)); h.run('probe');"), 1, 'exit code');
});

test('a file whose tests all pass exits 0', () => {
  eq(exitCodeOf("h.test('passes', () => h.eq(1, 1)); h.run('probe');"), 0, 'exit code');
});

test('a file that never calls run() exits 1', () => {
  eq(exitCodeOf("h.test('never run', () => {});"), 1, 'exit code');
});

test('a file with no test exits 1', () => {
  eq(exitCodeOf("h.run('probe');"), 1, 'exit code');
});

test('a test that never finishes exits 1', () => {
  eq(exitCodeOf("h.test('hangs', () => new Promise(() => {})); h.run('probe');"), 1, 'exit code');
});

run('harness');
