const test = require('node:test');
const assert = require('node:assert/strict');
const { normalizo } = require('../js/progress.js');

test('normalizon rezultatet dhe kufizon yjet nga 1 deri në 3', () => {
  assert.deepEqual(normalizo([3, 0, 2, 9, '1'], 5), [3, null, 2, null, null]);
});

test('plotëson rezultatet që mungojnë me null', () => {
  assert.deepEqual(normalizo([2], 3), [2, null, null]);
});

test('refuzon strukturat që nuk janë varg', () => {
  assert.deepEqual(normalizo({ 0: 3 }, 2), [null, null]);
});
