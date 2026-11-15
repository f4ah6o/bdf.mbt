// Verify actual PDF pixels with the independent Poppler renderer.
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import { PNG } from 'pngjs';
import { gradient_pdf } from '../../_build/js/debug/build/compat/pdf_gradient/pdf_gradient.js';

const dir = mkdtempSync(join(tmpdir(), 'bdf-pdf-gradient-'));
try {
  for (const kind of [0, 1, 2, 3, 4, 5, 6, 7, 8]) {
    const pdf = join(dir, `${kind}.pdf`), output = join(dir, `${kind}`);
    writeFileSync(pdf, gradient_pdf(kind));
    const run = spawnSync('pdftoppm', ['-r', '72', '-png', '-singlefile', pdf, output], { encoding: 'utf8' });
    assert.equal(run.status, 0, `pdftoppm failed: ${run.stderr || run.error}`);
    const image = PNG.sync.read(readFileSync(output + '.png'));
    assert.equal(image.width, 100); assert.equal(image.height, 100);
    const pixel = (x, y) => [...image.data.subarray((y * image.width + x) * 4, (y * image.width + x) * 4 + 3)];
    assert.deepEqual(pixel(5, 50), [255, 255, 255], 'translation keeps the left margin blank');
    assert.deepEqual(pixel(5, 5), [0, 255, 0], 'paint and alpha state are restored');
    if (kind >= 6) {
      let red = 0, blue = 0, ink = 0, black = 0;
      for (let y = 20; y < 70; y++) for (let x = 20; x < 80; x++) {
        const [r, , b] = pixel(x, y);
        if (x < 45 && r > b + 50) red++;
        if (x > 55 && b > r + 50) blue++;
        if (r < 150 || b < 150) ink++;
        if (r < 100 && b < 100) black++;
      }
      if (kind === 7) assert.ok(ink > 5, `solid fallback stroke: ${ink} colored pixels`);
      else if (kind === 8) assert.ok(black > 5 && red === 0 && blue === 0, 'default text is black');
      else assert.ok(red > 5 && blue > 5, `gradient text colors: ${red} red, ${blue} blue`);
      continue;
    }
    const inner = pixel(kind === 1 ? 50 : 25, 50), outer = pixel(75, 50);
    const contrast = kind === 3 ? 35 : 70;
    assert.ok(inner[0] > inner[2] + contrast, `red end: ${inner}`);
    assert.ok(outer[2] > outer[0] + contrast, `blue end: ${outer}`);
    if (kind === 3) assert.ok(inner[1] > 100 && outer[1] > 100, 'global alpha blends the gradient');
  }
  console.log('PDF axial and radial gradients render at translated positions in Poppler');
} finally {
  rmSync(dir, { recursive: true, force: true });
}
