const test = require('node:test');
const assert = require('node:assert/strict');
const rules = require('../js/traffic-rules.js');

const scenarios = [
  { y: { A: ['B'], B: [], C: ['A'] } },
  { y: { A: ['B', 'C'], B: [], C: [] } },
  { y: { A: ['B', 'C'], B: [], C: ['B'] } }
];

test('llogarit rendin për të tre skenarët e projektit', () => {
  assert.deepEqual(rules.llogaritRradhen(scenarios[0]).radha, [['B'], ['A'], ['C']]);
  assert.deepEqual(rules.llogaritRradhen(scenarios[1]).radha, [['B', 'C'], ['A']]);
  assert.deepEqual(rules.llogaritRradhen(scenarios[2]).radha, [['B'], ['C'], ['A']]);
});

test('identifikon bllokuesit që nuk kanë kaluar ende', () => {
  assert.deepEqual(rules.merrBllokuesit(scenarios[1], 'A', ['B']), ['C']);
});

test('refuzon varësitë rrethore', () => {
  const result = rules.llogaritRradhen({ y: { A: ['B'], B: ['A'] } });
  assert.match(result.gabim, /rrethore/);
});

test('raporton referencat që mungojnë', () => {
  const errors = rules.validoSkenarin({ y: { A: ['X'] } });
  assert.ok(errors.some((message) => message.includes('mungon')));
});

test('pranon skenarët e vlefshëm të projektit', () => {
  for (const scenario of scenarios) assert.deepEqual(rules.validoSkenarin(scenario), []);
});

const realScenarios = require('../js/scenarios.js');

test('të gjithë skenarët realë janë të vlefshëm', () => {
  assert.equal(realScenarios.length, 12);
  for (const scenario of realScenarios) {
    assert.deepEqual(rules.validoSkenarin(scenario), []);
  }
});

test('të gjithë skenarët realë kanë rend kalimi të plotë', () => {
  for (const scenario of realScenarios) {
    const result = rules.llogaritRradhen(scenario);
    assert.equal(result.gabim, null);
    assert.equal(result.radha.flat().length, scenario.cars.length);
  }
});
