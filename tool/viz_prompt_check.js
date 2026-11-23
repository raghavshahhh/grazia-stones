// node tool/viz_prompt_check.js — self-check for the AI Studio scale helpers in api/generate-visualization.js.
const assert = require('assert');
const fs = require('fs');
const path = require('path');
const { _pieceMm, _wallMm, _nearestAspect, _imageSize, _buildCompositePrompt } =
  require('../api/generate-visualization.js')._internals;

assert.deepStrictEqual(_pieceMm('size 300 × 300 mm, thickness 18 mm'), { w: 300, h: 300 });
assert.deepStrictEqual(_pieceMm('size 200 × 230.94 mm'), { w: 200, h: 231 });
assert.deepStrictEqual(_pieceMm('size 60 x 120 cm'), { w: 600, h: 1200 });
assert.strictEqual(_pieceMm('thickness 18 mm'), null);
assert.deepStrictEqual(_wallMm({ width: 12, height: 10, unit: 'ft' }), { w: 3658, h: 3048, label: '12 × 10 ft' });
assert.strictEqual(_wallMm({ width: 'x', height: 10, unit: 'ft' }), null);
assert.strictEqual(_wallMm({ width: 0.1, height: 0.1, unit: 'm' }), null);
assert.strictEqual(_nearestAspect({ width: 1280, height: 960 }), '4:3');
assert.strictEqual(_nearestAspect({ width: 720, height: 1280 }), '9:16');
const jpg = fs.readFileSync(path.join(__dirname, '../assets/images/brand_real/auth_relief_touch.jpg')).toString('base64');
assert.deepStrictEqual(_imageSize(jpg), { width: 940, height: 1674 });

const withWall = _buildCompositePrompt({ designSpec: 'size 300 × 300 mm', wallSize: { width: 12, height: 10, unit: 'ft' } });
assert.ok(withWall.includes('Each piece is 300 mm by 300 mm'));
assert.ok(withWall.includes('12 pieces across and 10 pieces up'));
assert.ok(_buildCompositePrompt({ designSpec: 'size 300 × 300 mm' }).includes('estimate it from the reference objects'));
console.log('viz prompt checks passed');
