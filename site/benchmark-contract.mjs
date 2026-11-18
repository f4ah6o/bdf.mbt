// Readback is deliberately separate from the timed conversion.
export const expectations = {
  'basic.docx': { pages: 3, views: 1, contains: ['BDF Word Converter'] },
  'basic.pptx': { pages: 5, views: 1, contains: ['BDF from PowerPoint', 'Bullets and levels'] },
  'basic.xlsx': { pages: 2, views: 2, sheets: [{ id: 'sheet1', title: 'Sales', contains: ['Quarterly sales'] }, { id: 'sheet3', title: 'Big', contains: ['row 301'] }], contains: [] },
  'many-slides.pptx': { pages: 100, views: 1, contains: ['Slide 1', 'Slide 100'], pageTexts: Array.from({length: 100}, (_, i) => `Slide ${i + 1}`) },
  'many-sheets.xlsx': { pages: 4, views: 4, sheets: Array.from({length: 4}, (_, i) => ({ id: `sheet${i+1}`, title: `Sheet${i+1}`, contains: [`Sheet${i+1} Row1`, `Sheet${i+1} Row3000`] })), contains: [] },
};
export function verifyReadback(result, expected) {
  if (!expected || !result || result.ok !== true || typeof result.text !== 'string') throw Error('BDF search/readback failed');
  const parsed = JSON.parse(result.text);
  if (!Array.isArray(parsed.views)) throw Error('BDF views missing');
  const views = parsed.views;
  if (views.some(v => !Array.isArray(v.pages))) throw Error('BDF pages missing');
  const pages = views.flatMap(v => v.pages);
  if (pages.length !== expected.pages || views.length !== expected.views) throw Error(`BDF incomplete: ${pages.length} pages / ${views.length} views; expected ${expected.pages} / ${expected.views}`);
  for (const sheet of expected.sheets ?? []) {
    const matches = views.filter(view => view.id === sheet.id);
    if (matches.length !== 1 || matches[0].kind !== 'sheet' || matches[0].title !== sheet.title || matches[0].pages.length !== 1) throw Error(`BDF missing, duplicate or non-grid sheet ${sheet.title}`);
    if (views.filter(view => view.title === sheet.title).length !== 1) throw Error(`BDF duplicate sheet name ${sheet.title}`);
    const text = matches[0].pages[0].text ?? '';
    for (const term of sheet.contains) if (!text.includes(term)) throw Error(`BDF sheet ${sheet.title} missing content: ${term}`);
  }
  for (const [i, term] of (expected.pageTexts ?? []).entries()) if ((pages[i]?.text ?? '').trim() !== term) throw Error(`BDF missing page ${i + 1} content`);
  const text = pages.map(p => p.text ?? '').join('\n');
  for (const term of expected.contains) if (!text.includes(term)) throw Error(`BDF missing content: ${term}`);
  return { pages: pages.length, views: views.length };
}
export function nonemptyBytes(value) {
  if (!(value instanceof Uint8Array) || !value.length) throw Error('empty conversion output');
  return value;
}
export function wasmBytes(result) {
  if (!result || result.ok !== true || typeof result.bdf !== 'string') throw Error('wasm conversion failed');
  const raw = atob(result.bdf); return nonemptyBytes(Uint8Array.from(raw, c => c.charCodeAt(0)));
}
export function median(values) {
  if (values.length < 3 || values.some(x => !Number.isFinite(x) || x < 0)) throw Error('at least three valid samples required');
  const sorted = [...values].sort((a,b)=>a-b), i = Math.floor(sorted.length/2);
  return sorted.length % 2 ? sorted[i] : (sorted[i-1]+sorted[i])/2;
}

// The clock stops before readback; only verified samples enter aggregation.
export async function collectSamples({ convert, verify, warmup, iterations, now = () => performance.now() }) {
  const samples = [], failures = [];
  for (let i = 0; i < warmup + iterations; i++) {
    try {
      const start = now(); const output = await convert(); const elapsed = now() - start;
      await verify(output);
      if (i >= warmup) samples.push(elapsed);
    } catch (error) { failures.push({round:i+1,error:String(error)}); }
  }
  return { value: samples.length >= 3 ? median(samples) : null, failures };
}
