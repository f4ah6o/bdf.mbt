import assert from 'node:assert/strict';
import {test} from 'node:test';
import {correctLegacyBlueReference,assertOmissionWarnings} from './pdf-smoke-contract.mjs';
test('legacy reference repair changes only blue channel and preserves all positions',()=>{
 const input=Buffer.from([0,0,255,255,100,100,255,255,80,80,80,255,255,255,255,255]);const before=Buffer.from(input);
 const result=correctLegacyBlueReference(input);
 assert.deepEqual(result.data,Buffer.from([0,0,0,255,100,100,100,255,80,80,80,255,255,255,255,255]));assert.equal(result.changed,2);assert.deepEqual(input,before);
 assert.equal(correctLegacyBlueReference(result.data).changed,0);
});
test('reference repair rejects unrelated colors and transparency',()=>{
 for(const pixel of [[255,0,0,255],[0,255,0,255],[0,0,255,0]])assert.throws(()=>correctLegacyBlueReference(Buffer.from(pixel)));
 assert.throws(()=>correctLegacyBlueReference(Buffer.from([0])));
});
test('warning contract rejects loss, duplicates, wrong image, PNG omission, and obsolete generic wording',()=>{
 const expected=['image svg-hash is omitted: only JPEG images are supported','a mask is omitted; its mask content is not drawn'];
 assertOmissionWarnings(expected,expected);assertOmissionWarnings([...expected].reverse(),expected);
 for(const actual of [[],expected.slice(0,1),[...expected,expected[0]],['an image is omitted',expected[1]],[expected[0].replace('svg-hash','png-hash'),expected[1]],[...expected,'image png-hash is omitted']])assert.throws(()=>assertOmissionWarnings(actual,expected));
});
