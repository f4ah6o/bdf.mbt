// Local trusted-sample investigation only. Run under an external timeout.
// Outputs stay in ignored scratch; this is not a hostile-input sandbox.
import { createServer } from 'node:http';
import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { resolve, extname } from 'node:path';
import { chromium } from 'playwright';
import { createHash } from 'node:crypto';
import { verifyOracle } from './oracle.mjs';
const root = process.cwd(), out = resolve(root, process.env.PPTX_PATTERN_OUTPUT ?? '_scratch/pptx-pattern-public');
const oracleSha256 = await verifyOracle(resolve(root, 'node_modules/@bdfkit/convert-all/dist/converter.wasm'));
await mkdir(out, { recursive: true });
const inputs = process.env.PPTX_PATTERN_INPUTS ? JSON.parse(process.env.PPTX_PATTERN_INPUTS) : [['features', resolve(root, 'site/samples/features.pptx')]];
if (!Array.isArray(inputs) || inputs.length > 16)
    throw Error('at most 16 inputs');
const server = createServer(async (req, res) => { try {
    let path = new URL(req.url, 'http://x').pathname;
    if (path === '/') {
        res.setHeader('content-type', 'text/html');
        res.end('<script type="importmap">{"imports":{"@bdfkit/core":"/node_modules/@bdfkit/core/dist/index.js"}}</script>');
        return;
    }
    let f = resolve(root, '.' + path);
    if (!f.startsWith(root + '/'))
        throw Error();
    res.setHeader('content-type', ({ '.js': 'text/javascript', '.wasm': 'application/wasm' })[extname(f)] ?? 'application/octet-stream');
    res.end(await readFile(f));
}
catch {
    res.writeHead(404).end();
} });
await new Promise(r => server.listen(0, '127.0.0.1', r));
const browser = await chromium.launch({ headless: true });
try {
    const page = await browser.newPage({ viewport: { width: 1400, height: 1200 }, deviceScaleFactor: 1 });
    await page.goto('http://127.0.0.1:' + server.address().port);
    let reports = [];
    for (const [name, file] of inputs) {
        if (!/^[A-Za-z0-9_-]+$/.test(name))
            throw Error('unsafe output name');
        const bytes = await readFile(file);
        if (bytes.length > 16 * 1024 * 1024)
            throw Error('input exceeds 16 MiB');
        let r = await page.evaluate(async ({ name, data }) => {
            const { Converter } = await import('/node_modules/@bdfkit/convert/dist/index.js');
            const { BdfDocument, BufferSource, decodeTextIndex, decodeObject, opHistogram, walk } = await import('@bdfkit/core');
            const { PageRenderer } = await import('/node_modules/@bdfkit/render/dist/page.js');
            const { bdf_create_native_converter } = await import('/_build/js/debug/build/browser/browser.js');
            const converters = { upstream: new Converter(new Worker('/node_modules/@bdfkit/convert/dist/worker.js', { type: 'module' }), '/node_modules/@bdfkit/convert-all/dist/converter.wasm'), moon: bdf_create_native_converter('/_build/js/debug/build/native_converter_worker/native_converter_worker.js') };
            const result = { name };
            for (const [k, c] of Object.entries(converters)) {
                await c.ready;
                const started = performance.now();
                const converted = await c.convert(Uint8Array.from(data), { name: name + '.pptx' });
                const doc = await BdfDocument.open(new BufferSource(converted.bdf));
                let objects = [];
                for (const p of doc.manifest.parts) {
                    if (p.t === 'obj') {
                        const o = decodeObject(await doc.part(p.h));
                        let commands = [];
                        walk(o, new Proxy({}, { get: (_, op) => (...args) => commands.push({ op, args }) }));
                        objects.push({ hash: p.h, hist: opHistogram(o), commands, object: o });
                    }
                }
                const view = doc.manifest.views[0], p = view.pages[4], scale = 1, canvas = document.createElement('canvas');
                if (!(p.w > 0 && p.h > 0 && p.w <= 4096 && p.h <= 4096))
                    throw Error('page exceeds 4096px bound');
                canvas.width = Math.ceil(p.w);
                canvas.height = Math.ceil(p.h);
                let ctx = canvas.getContext('2d'), glyphCalls = [];
                const old = ctx.fillText.bind(ctx);
                ctx.fillText = (s, x, y, ...rest) => { glyphCalls.push({ text: s, x, y, font: ctx.font, matrix: Array.from(ctx.getTransform().toFloat64Array()) }); return old(s, x, y, ...rest); };
                const renderer = new PageRenderer(doc);
                await renderer.renderPage(ctx, p, { scale, background: '#ffffff' });
                let png = canvas.toDataURL();
                renderer.dispose();
                result[k] = { elapsedMs: performance.now() - started, warnings: converted.warnings, summary: converted.summary, manifest: doc.manifest, text: view.textIndex ? decodeTextIndex(await doc.part(view.textIndex)) : [], objects, glyphCalls, png, bdf: Array.from(converted.bdf) };
                c.terminate();
            }
            return result;
        }, { name, data: Array.from(bytes) });
        r.input = { bytes: bytes.length, sha256: createHash('sha256').update(bytes).digest('hex') };
        for (const k of ['upstream', 'moon']) {
            await writeFile(out + '/' + name + '-' + k + '.png', Buffer.from(r[k].png.split(',')[1], 'base64'));
            delete r[k].png;
            await writeFile(out + '/' + name + '-' + k + '.bdf', Buffer.from(r[k].bdf));
            delete r[k].bdf;
        }
        await writeFile(out + '/' + name + '.json', JSON.stringify(r, null, 2));
        reports.push({ name, input: r.input, upstream: { text: r.upstream.text.length, glyphs: r.upstream.glyphCalls.length }, moon: { text: r.moon.text.length, glyphs: r.moon.glyphCalls.length } });
        console.log(JSON.stringify(reports.at(-1)));
    }
    await writeFile(out + '/run.json', JSON.stringify({ browser: browser.version(), oracleSha256, reports }, null, 2));
}
finally {
    await browser.close();
    await new Promise(r => server.close(r));
}
