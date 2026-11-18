import assert from 'node:assert/strict';
import {canonical,differences,profiles} from './export-audit.mjs';
const good=()=>({ok:true,markdown:'a\n',files:[{name:'images/a.png',bytes:'YQ=='}],warnings:[],views:1,images:1,tables:0});
assert.equal(new Set(profiles).size,6);
assert.deepEqual(differences(canonical(good()),canonical(good())),[]);
for(const key of ['markdown','files','warnings','views','images','tables']){
 const a=good(),b=good();b[key]=({markdown:'a',files:[{name:'images/a.png',bytes:'Yg=='}],warnings:['warning'],views:2,images:2,tables:1})[key];
 assert.deepEqual(differences(a,b),[key]);
}
for(const key of ['markdown','files','warnings','views','images','tables']){const a=good();delete a[key];assert.throws(()=>canonical(a));}
for(const a of [{}, {ok:false}, {...good(),files:[{name:'a',bytes:'not base64'}]}, {...good(),tables:-1}, {...good(),files:[{name:'a',bytes:''},{name:'a',bytes:''}]}])assert.throws(()=>canonical(a));
assert.deepEqual(differences({ok:false,error:'one'},{ok:false,error:'one'}),['error']);
assert.deepEqual(differences({ok:false,error:'one'},good()),['error']);
const a=good();a.files.push({name:'images/0.png',bytes:''});const b=structuredClone(a);b.files.reverse();assert.deepEqual(differences(canonical(a),canonical(b)),[]);
console.log('export audit strict comparison tests PASS');
