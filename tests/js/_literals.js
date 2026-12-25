/* SF-APP-WORDS-1: every string literal of a script, as the text it makes.
 *
 * The app has no build step and no dependency (tests/js/_harness.js says why),
 * so this is a small scanner, not a parser. It knows what it must know to read
 * each literal once: the two quote marks, the template literal with its
 * ${ } code, a comment, and a slash that opens a regular expression.
 *
 * A sentence of the page is often several literals with a value between them:
 * 'Job #' + issue + ': the state is Not known.'. So the literals of one chain
 * of + come back as one text, with VALUE in the place of each value. A literal
 * inside such a value (a ternary, a call) comes back as a text of its own.
 */
'use strict';

const VALUE = '\u25C7';
// A slash after one of these opens a regular expression; after a value it divides.
const REGEX_AFTER_SIGN = new Set(['(', ',', '=', ':', '[', '!', '&', '|', '?', '{', '}', ';', '+', '-', '*', '%', '>', '<', '~', '^']);
const REGEX_AFTER_WORD = new Set(['return', 'typeof', 'case', 'in', 'of', 'do', 'else', 'yield', 'await', 'delete', 'void', 'instanceof', 'new', 'throw']);
const ESCAPES = { n: '\n', t: '\t', r: '\r', b: '\b', f: '\f', v: '\v', 0: '\0' };

/* The tokens of a script: { kind: 'text' | 'word' | 'sign' | 'regex', value,
 * at }, and for a template literal { kind: 'template', parts, at }, where a
 * part is a string or the tokens of one ${ }. It throws on a literal or a
 * comment with no end: a scan that lost its place must not look like a pass. */
function tokensOf(src) {
  let i = 0;
  const lost = (what, at) => { throw new Error(`the scan found ${what} with no end at line ${src.slice(0, at).split('\n').length}`); };
  function escaped() {
    const c = src[i + 1];
    if (c === 'u' || c === 'x') {
      const m = src.slice(i).match(/^\\(?:u\{([0-9a-fA-F]+)\}|u([0-9a-fA-F]{4})|x([0-9a-fA-F]{2}))/);
      if (!m) { lost('an escape', i); }
      i += m[0].length;
      return String.fromCodePoint(parseInt(m[1] || m[2] || m[3], 16));
    }
    i += 2;
    if (c === '\n') { return ''; }
    return Object.prototype.hasOwnProperty.call(ESCAPES, c) ? ESCAPES[c] : c;
  }
  function template() {
    const at = i++;
    const parts = [];
    let text = '';
    while (i < src.length) {
      if (src[i] === '\\') { text += escaped(); continue; }
      if (src[i] === '`') { i++; parts.push(text); return { kind: 'template', parts, at }; }
      if (src[i] === '$' && src[i + 1] === '{') { i += 2; parts.push(text); text = ''; parts.push(code(true)); continue; }
      text += src[i++];
    }
    return lost('a template literal', at);
  }
  function quoted() {
    const at = i, mark = src[i++];
    let text = '';
    while (i < src.length && src[i] !== '\n') {
      if (src[i] === '\\') { text += escaped(); continue; }
      if (src[i] === mark) { i++; return { kind: 'text', value: text, at }; }
      text += src[i++];
    }
    return lost('a string', at);
  }
  function regex() {
    const at = i++;
    let inClass = false;
    while (i < src.length && src[i] !== '\n') {
      const c = src[i];
      if (c === '\\') { i += 2; continue; }
      if (c === '[') { inClass = true; } else if (c === ']') { inClass = false; }
      i++;
      if (c === '/' && !inClass) { while (/[a-z]/.test(src[i] || '')) { i++; } return { kind: 'regex', value: src.slice(at, i), at }; }
    }
    return lost('a regular expression', at);
  }
  function code(inTemplate) {
    const out = [];
    let depth = 0;
    const start = i;
    while (i < src.length) {
      const c = src[i], two = src.slice(i, i + 2), last = out[out.length - 1];
      if (/\s/.test(c)) { i++; continue; }
      if (two === '//') { while (i < src.length && src[i] !== '\n') { i++; } continue; }
      if (two === '/*') { const end = src.indexOf('*/', i + 2); if (end < 0) { lost('a comment', i); } i = end + 2; continue; }
      if (c === '"' || c === "'") { out.push(quoted()); continue; }
      if (c === '`') { out.push(template()); continue; }
      if (c === '/' && (!last || (last.kind === 'sign' && REGEX_AFTER_SIGN.has(last.value)) || (last.kind === 'word' && REGEX_AFTER_WORD.has(last.value)))) { out.push(regex()); continue; }
      const word = src.slice(i).match(/^[A-Za-z0-9_$]+/);
      if (word) { out.push({ kind: 'word', value: word[0], at: i }); i += word[0].length; continue; }
      if (inTemplate && c === '}' && depth === 0) { i++; return out; }
      if (c === '{') { depth++; } else if (c === '}') { depth--; }
      out.push({ kind: 'sign', value: c, at: i });
      i++;
    }
    return inTemplate ? lost('the code of a template literal', start) : out;
  }
  return code(false);
}

const isText = t => !!t && (t.kind === 'text' || t.kind === 'template');
const OPEN = new Set(['(', '[', '{']);
const CLOSE = new Set([')', ']', '}']);

/* Each text of a script: { text, line, literals }. literals is how many
 * literals the text was made from, so the texts together say how many literals
 * the scan read. */
function literalTexts(src) {
  const out = [];
  const read = (tokens) => {
    for (let k = 0; k < tokens.length; k++) {
      if (!isText(tokens[k])) { continue; }
      const made = { text: '', line: src.slice(0, tokens[k].at).split('\n').length, literals: 0 };
      out.push(made);
      const add = (t) => {
        made.literals++;
        if (t.kind === 'text') { made.text += t.value; return; }
        for (const part of t.parts) { if (typeof part === 'string') { made.text += part; } else { made.text += VALUE; read(part); } }
      };
      add(tokens[k]);
      while (tokens[k + 1] && tokens[k + 1].kind === 'sign' && tokens[k + 1].value === '+') {
        const from = k + 2;
        let to = from, depth = 0;
        for (; to < tokens.length; to++) {
          const t = tokens[to];
          if (t.kind !== 'sign') { continue; }
          if (OPEN.has(t.value)) { depth++; continue; }
          if (CLOSE.has(t.value)) { if (depth === 0) { break; } depth--; continue; }
          if (depth === 0 && ['+', ',', ';', '?', ':', '&', '|', '=', '<', '>'].includes(t.value)) { break; }
        }
        const operand = tokens.slice(from, to);
        if (!operand.length) { break; }
        if (operand.length === 1 && isText(operand[0])) { add(operand[0]); } else { made.text += VALUE; read(operand); }
        k = to - 1;
      }
    }
  };
  read(tokensOf(src));
  return out;
}

module.exports = { literalTexts, tokensOf, VALUE };
