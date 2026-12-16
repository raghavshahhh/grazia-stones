const test = require('node:test');
const assert = require('node:assert');
const { _buildWallLayoutPrompt } = require('../../api/generate-visualization.js')._internals;

test('wall layout prompt states the true size and grid, and forbids re-tiling', () => {
  const p = _buildWallLayoutPrompt({
    scene: '10 by 10 ft wall pe ye design lagao',
    designSpec: 'size 762 x 1219 mm',
    wallSize: { width: 10, height: 10, unit: 'ft' },
  });
  assert.match(p, /3048 mm wide by 3048 mm high/);
  assert.match(p, /4 pieces across and 3 pieces up, each 762 × 1219 mm/);
  assert.match(p, /Do not re-tile, resize, enlarge/);
  assert.match(p, /Hindi or Hinglish/);
});
