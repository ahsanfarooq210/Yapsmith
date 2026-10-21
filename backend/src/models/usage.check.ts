import assert from 'node:assert/strict';
import { recordUse, usedToday } from './usage';

assert.equal(usedToday('a', '2026-10-21'), 0);
assert.equal(recordUse('a', '2026-10-21'), 1);
assert.equal(recordUse('a', '2026-10-21'), 2);
assert.equal(usedToday('b', '2026-10-21'), 0, 'keys are separate');
assert.equal(usedToday('a', '2026-10-22'), 0, 'a new day starts at zero');
assert.equal(recordUse('a', '2026-10-22'), 1);

console.log('usage checks passed');
