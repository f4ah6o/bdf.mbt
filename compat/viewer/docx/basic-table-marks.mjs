import assert from 'node:assert/strict';

const cells = [
  ['A1 col', 'Item'], ['B1 col', 'Quantity'], ['C1 col', 'Note'],
  ['A2', 'Apples'], ['B2', '12'], ['C2:C3', 'Fresh from the orchard'],
  ['A3', 'Pears'], ['B3', '7'], ['A4:B4', 'Total of the fruit above, in one merged '],
  ['C4', '合計は'],
];
const isMark = (op, mark) => op[0] === 'mark' && op[1] === mark;
function nextText(ops, index) {
  return ops.slice(index + 1).find(op => op[0] === 'fillText')?.[1];
}

/** The test fixture has one physical table; its wrapped last-row cell is
 * the only additional LINE. Preserve every other old command and resource. */
export function withoutBasicTableMarks(ops) {
  let opened = false, closed = false, wrapped = false, cell = 0;
  const baseline = [];
  for (const [i, op] of ops.entries()) {
    if (isMark(op, 9)) {
      assert.equal(opened, false);
      assert.deepEqual(op, ['mark', 9, '']);
      assert.deepEqual(ops[i + 1], ['mark', 2, cells[0][0]]);
      opened = true;
    } else if (isMark(op, 2)) {
      assert.ok(opened && !closed);
      assert.deepEqual([op[2], nextText(ops, i)], cells[cell++]);
    } else if (opened && !closed && isMark(op, 1)) {
      assert.equal(cell, 9);
      assert.equal(wrapped, false);
      assert.equal(nextText(ops, i), 'cell');
      wrapped = true;
    } else if (opened && !closed && isMark(op, 11)) {
      assert.deepEqual(op, ['mark', 11, '']);
      assert.equal(cell, cells.length);
      assert.equal(nextText(ops, i), 'An inline picture ');
      closed = true;
    } else {
      baseline.push(op);
    }
  }
  assert.deepEqual([opened, closed, wrapped, cell], [true, true, true, cells.length]);
  return baseline;
}

export function assertBasicTableMarkStrings(oldStrings, newStrings) {
  const added = cells.map(([address]) => address);
  assert.deepEqual(newStrings.filter(text => !oldStrings.includes(text)), added);
  assert.deepEqual(newStrings.filter(text => !added.includes(text)), oldStrings);
}
