import test from 'node:test';import assert from 'node:assert/strict';
import {firstDifference,parseRender,parseText,compareChannels,sha256} from './compare.mjs';
import {options,readManifest,validateInput,runBounded,selectDocuments} from './verify.mjs';
test('fixed manifest has six defaults, 43 unique documents, no bytes',()=>{const m=readManifest();assert.equal(m.documents.length,43);assert.equal(m.documents.filter(d=>d.default).length,6);assert.equal(m.documents.filter(d=>d.sha256).length,32);});
test('first difference tracks record kind and nested position',()=>{assert.deepEqual(firstDifference([{counts:{text:1}}],[{counts:{text:2}}]),{path:'$[0].counts.text',expected:1,actual:2});assert.equal(firstDifference({a:[]},{a:[1]}).path,'$.a.length');assert.equal(firstDifference({},{}),null);assert.equal(firstDifference({x:1},{}).path,'$.x');});
test('strict pinned render parser retains diagnostics',()=>{assert.deepEqual(parseRender('page 1: {"fill": 2, "text": 1} clips 3 images 0 skipped {"X": 1} hidden 5\n'),[{page:1,counts:{fill:2,text:1},clips:3,images:0,skipped:{X:1},hidden:5}]);assert.throws(()=>parseRender('page 1: {}'),/unrecognized/);assert.throws(()=>parseRender('page 1: {"bogus": 2} clips 1 images 0 skipped {}'),/unknown/);});
test('text pages preserve interior whitespace and reject unreadable',()=>{assert.deepEqual(parseText('--- page 1\na\n--- page 2\nb\n',2),['a','b']);assert.throws(()=>parseText('--- page 1 (not readable: X)\n',1));assert.throws(()=>parseText('--- page 2\na\n',1));assert.throws(()=>parseText('--- page 1\na\n',2));});
test('three-channel pass is not pages-only pass',()=>{const o={pages:'page 1 1x1\n',render:'page 1: {"text": 1} clips 1 images 0 skipped {}\n',text:'--- page 1\nx\n'};const c={pages:['page 1 1x1'],render:[{page:1,counts:{text:1}}],text:['x']};assert.equal(compareChannels(o,c).status,'PASS');assert.equal(compareChannels(o,{...c,text:['y']}).channels.text.firstDifference.path,'$.text[0]');assert.equal(compareChannels(o,{...c,render:[{page:1,counts:{text:2}}]}).status,'DIFF');});
test('inputs require pinned size, magic and content hash',()=>{const b=Buffer.from('synthetic fixture');const d={size:b.length,first16:b.subarray(0,16).toString('hex'),sha256:sha256(b)};validateInput(b,d);assert.throws(()=>validateInput(b,{...d,sha256:null}),/no verified/);assert.throws(()=>validateInput(b,{...d,sha256:'0'.repeat(64)}),/SHA256/);assert.throws(()=>validateInput(b,{...d,size:2}),/size/);});
test('CLI rejects unknown and missing options',()=>{assert.equal(options(['--all']).all,true);assert.throws(()=>options(['--out']));assert.throws(()=>options(['--bogus']));});
test('bounded process failure does not become pass',()=>{assert.throws(()=>runBounded(process.execPath,['--max-old-space-size=64','-e','process.exit(3)'],{node:true}),/exit 3/);});
test('strings report first differing code point without whole document text',()=>{const d=firstDifference('hello\nworld','hello world','$.text[0]');assert.equal(d.codePointIndex,5);assert.equal(d.expected,'\nworld');assert.equal(d.actual,' world');});
test('report distinguishes compared and uncompared rendering properties',()=>{const o={pages:'page 1 1x1\n',render:'page 1: {} clips 1 images 0 skipped {}\n',text:'--- page 1\n\n'};const r=compareChannels(o,{pages:['page 1 1x1'],render:[{page:1,counts:{}}],text:['']});assert.equal(r.status,'PASS');assert.ok(r.uncompared.includes('render.operationGeometry'));assert.ok(r.compared.includes('render.drawingKindCounts'));});
test('binder names compare decoded Rust Debug and JSON escapes without false differences',async()=>{
  const {parsePages,decodeQuoted}=await import('./compare.mjs');
  const value='quote" slash\\ newline\n tab\t nul\0 control\x01 unicode\u0085';
  const rust='"quote\\" slash\\\\ newline\\n tab\\t nul\\0 control\\u{1} unicode\\u{85}"';
  assert.equal(decodeQuoted(rust).value,value);
  assert.deepEqual(parsePages(`binder ${rust}\n  document 1 ${rust}: pages 1..2\n`),parsePages(`binder ${JSON.stringify(value)}\n  document 1 ${JSON.stringify(value)}: pages 1..2\n`));
  assert.throws(()=>decodeQuoted('"\\u{110000}"'));assert.throws(()=>decodeQuoted('"\\bad'));
});
test('no-build evidence rejects changed dependency, adapter, SDK or HEAD',async()=>{
  const {assertFresh}=await import('./build-evidence.mjs');
  const saved={commit:'a',allLocalMoonSources:'a',dependencies:'a',core:'a',tools:'a',npmRuntime:'a',adapterSha256:'a'};
  assert.doesNotThrow(()=>assertFresh(saved,structuredClone(saved)));
  for(const key of Object.keys(saved))assert.throws(()=>assertFresh(saved,{...saved,[key]:'changed'}),/rebuild required/);
});

test('revised acceptance requires acquired32 and never counts unavailable11 as PASS',()=>{
 const m=readManifest();const full=selectDocuments(m,true),subset=selectDocuments(m,false);
 assert.equal(full.documents.length,32);assert.equal(subset.documents.length,6);assert.equal(full.excluded.length,11);
 assert.ok(full.excluded.every(d=>d.status==='EXCLUDED'));assert.ok(full.documents.every(d=>d.sha256));
 assert.deepEqual(full.excluded,subset.excluded);
});

test('layout adapter preserves text/order and uses explicit geometric separators',async()=>{
 const {layoutText,isBlankText,pageRun}=await import('./text-layout.mjs');
 const r={text:'a',x:0,y:10,size:10,advance:5,angle:0};
 assert.equal(layoutText([r,{...r,text:'b',x:11}]),'ab');
 assert.equal(layoutText([r,{...r,text:'b',x:11.01}]),'a b');
 assert.equal(layoutText([r,{...r,text:' b ',y:15.01}]),'a\n b ');
 assert.equal(layoutText([r,{...r,text:'b',angle:2}]),'a\nb');
 assert.equal(layoutText([r,{...r,text:'   ',y:40},{...r,text:'b',x:5}]),'ab');
 assert.ok(isBlankText('\u0085\u3000'));assert.ok(!isBlankText('\ufeff'));
 assert.equal(pageRun({...r,matrix:[2,0,0,2,0,0]}).size,20);
});
