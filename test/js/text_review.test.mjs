// The Text from Word page's keys and the reviews its two former pages kept, run with
// `node --test`.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { TextReview, keyAction, saveFile, scrollUntilStill, takeOldReview, toTop } from '../../assets/js/text_review.mjs';

const elements = {
  body: { tagName: 'BODY' },
  textarea: { tagName: 'TEXTAREA' },
  select: { tagName: 'SELECT' },
  'input[text]': { tagName: 'INPUT', type: 'text' },
  'input[file]': { tagName: 'INPUT', type: 'file' },
  'input[checkbox]': { tagName: 'INPUT', type: 'checkbox' },
};

function key(key, target = 'body', more = {}) {
  const element = elements[target];
  const closest = (selector) => (selector.split(', ').includes(element.tagName.toLowerCase()) ? element : null);
  return { key, target: { ...element, closest }, ...more };
}

test('N goes to the next piece to look at from anywhere outside a text field', () => {
  for (const target of ['body', 'input[file]', 'input[checkbox]']) {
    assert.equal(keyAction(key('n', target), false), 'next', target);
  }
  assert.equal(keyAction(key('N'), false), 'next');
});

test('a text field keeps its keys', () => {
  for (const target of ['textarea', 'select', 'input[text]']) {
    assert.equal(keyAction(key('n', target), true), null, target);
  }
});

test('with a modifier the key is the browser’s', () => {
  for (const modifier of ['ctrlKey', 'metaKey', 'altKey']) {
    assert.equal(keyAction(key('n', 'body', { [modifier]: true }), true), null, modifier);
  }
});

test('the open piece’s keys do nothing with no piece open', () => {
  for (const name of ['m', 'e', 'a', 'Escape', 'Enter', '7']) {
    assert.equal(keyAction(key(name), false), null, name);
  }
  assert.equal(keyAction(key("'"), false), 'next_bookmark');
});

test('with a piece open: bookmark, stanza and its fill, close, fine, and a digit for a kind', () => {
  assert.equal(keyAction(key('m'), true), 'bookmark');
  assert.equal(keyAction(key('e'), true), 'stanza');
  assert.equal(keyAction(key('a'), true), 'fill_stanza');
  assert.equal(keyAction(key('Escape'), true), 'close');
  assert.equal(keyAction(key('Enter'), true), 'fine');
  assert.deepEqual(keyAction(key('1'), true), { kind: 0 });
  assert.deepEqual(keyAction(key('0'), true), { kind: 9 });
  assert.equal(keyAction(key('x'), true), null);
});

function storage(items) {
  return {
    items: { ...items },
    getItem(key) { return this.items[key] ?? null; },
    removeItem(key) { delete this.items[key]; },
  };
}

test('an old page’s review is taken once, and both old keys go', () => {
  const kept = { paragraphs: [], corrections: [] };
  const store = storage({
    'playcode.unmarked.p1': JSON.stringify(kept),
    'playcode.premarked.p1': '{e}Escena 1',
    'playcode.unmarked.p2': 'x',
  });

  assert.deepEqual(takeOldReview(store, 'p1'), { restore: { ...kept, format: 'unmarked' } });
  assert.deepEqual(Object.keys(store.items), ['playcode.unmarked.p2']);
  assert.equal(takeOldReview(store, 'p1'), null);
});

test('the premarked page kept its text, which is pasted again', () => {
  const store = storage({ 'playcode.premarked.p1': '{e}Escena 1' });

  assert.deepEqual(takeOldReview(store, 'p1'), { paste: '{e}Escena 1' });
  assert.deepEqual(store.items, {});
});

test('a broken old review is dropped with its key', () => {
  const store = storage({ 'playcode.unmarked.p1': '{broken', 'playcode.premarked.p1': '' });

  assert.equal(takeOldReview(store, 'p1'), null);
  assert.deepEqual(store.items, {});
});

function hookOver(localStorage) {
  Object.defineProperty(globalThis, 'localStorage', { value: localStorage, configurable: true });
  const pushed = [];
  return { ...TextReview, key: 'playcode.text.p1', kept: null, pushed, pushEvent: (event) => pushed.push(event) };
}

test('a review the browser has no room for is said to the page', () => {
  const hook = hookOver({ setItem() { throw new Error('QuotaExceededError'); } });

  hook.keep({ corrections: [] });

  assert.deepEqual(hook.pushed, ['not_kept']);
});

test('a review the browser keeps says nothing', () => {
  const store = { setItem(key, value) { this[key] = value; } };
  const hook = hookOver(store);

  hook.keep({ corrections: [] });

  assert.deepEqual(hook.pushed, []);
  assert.equal(store['playcode.text.p1'], '{"corrections":[]}');
});

// A reconnect (a deploy, a dropped network) joins a new server process, which starts with
// no review, and LiveView calls the hook's reconnected(), not mounted(), again.
test('a review kept is given back to the page when it reconnects', () => {
  const hook = hookOver({});
  hook.kept = { format: 'premarked', paragraphs: [], corrections: [] };

  hook.reconnected();

  assert.deepEqual(hook.pushed, ['restore']);
});

test('a page with no review kept asks for nothing when it reconnects', () => {
  const hook = hookOver({});

  hook.reconnected();

  assert.deepEqual(hook.pushed, []);
});

test('a file the page sends is saved under its name', () => {
  const clicked = [];
  const doc = { createElement: (tag) => ({ tag, click() { clicked.push(this); } }) };

  saveFile({ name: 'EMOTHE0001 premarked.docx', data: 'UEsDBA==' }, doc);

  assert.equal(clicked.length, 1);
  assert.equal(clicked[0].tag, 'a');
  assert.equal(clicked[0].download, 'EMOTHE0001 premarked.docx');
  assert.equal(clicked[0].href, 'data:application/vnd.openxmlformats-officedocument.wordprocessingml.document;base64,UEsDBA==');
});

function movingLine(tops) {
  let calls = 0;
  const line = {
    scrollIntoView() { calls += 1; },
    getBoundingClientRect() { return { top: tops[Math.min(calls, tops.length) - 1] }; },
  };
  return { line, calls: () => calls };
}

const now = (step) => step();

test('a far line is scrolled to again until it holds still for three frames', () => {
  const { line, calls } = movingLine([48684, 2310, 182, 182, 182, 182]);
  scrollUntilStill(line, now);
  assert.equal(calls(), 6);
});

test('a line that never settles is scrolled to a bounded number of times', () => {
  let top = 0;
  let calls = 0;
  const line = { scrollIntoView() { calls += 1; }, getBoundingClientRect() { top += 10; return { top }; } };
  scrollUntilStill(line, now);
  assert.equal(calls, 21);
});

test('a heading goes to the top of the rows box, which alone scrolls', () => {
  const box = { scrollTop: 1000, scrollIntoView() {}, getBoundingClientRect: () => ({ top: 135 }) };
  const row = { closest: () => box, getBoundingClientRect: () => ({ top: 135 + 4200 - (box.scrollTop - 1000) }) };
  scrollUntilStill(row, now, 20, toTop);
  assert.equal(box.scrollTop, 5200);
});
