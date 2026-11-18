// Reproduce the reviewed correction from immutable OLD references, not exports.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFile,writeFile} from 'node:fs/promises';
import {resolve} from 'node:path';
import {createHash} from 'node:crypto';
import {PNG} from 'pngjs';
import {correctLegacyBlueReference} from '../../pdf-smoke-contract.mjs';
const root=resolve(import.meta.dirname,'../../../..'),hash=x=>createHash('sha256').update(x).digest('hex');
const source='057567dd1fe1936e886c9aed0fc2304b42fbe0d0';
assert.equal(hash(await readFile(resolve(root,'site/form/samples/form-pages.docx'))),'60d0547e09b4ea25a9485045ef305d97faa933440dd51325af215883bb592a85');
assert.equal(hash(await readFile(resolve(root,'site/form/samples/form-pages.json'))),'b5b059905afa0a6d2dc76897da3458ee7cdf36bc1cedfcbf3b8ef3f7e6e98a2b');
for(const [page,expected,count]of [[1,'6b46837e4a064099019ebd63d8cafeb1e3e91812ac6e13761d51c194a4da0cda',4078],[2,'d5e7f594ca26d183a3a814c619c45102978038f41d1f7fe56eccb9a6391877da',974]]){
 const path=`plugin/test/fixtures/pdf-visual/pages-${page}.png`;
 const bytes=execFileSync('git',['show',source+':'+path],{cwd:root});assert.equal(hash(bytes),expected);
 const image=PNG.sync.read(bytes),result=correctLegacyBlueReference(image.data);assert.equal(result.changed,count);image.data=result.data;
 const output=PNG.sync.write(image);
 if(process.argv.includes('--write'))await writeFile(resolve(root,path),output);else assert.deepEqual(await readFile(resolve(root,path)),output);
 console.log(`page ${page}: ${count} blue-channel corrections; no geometry changes`);
}
