import { readFileSync,writeFileSync,mkdirSync } from 'node:fs';
import { jpeg_pdf,jpeg_warnings,jpeg_extra_pdf,jpeg_extra_warnings } from '../../_build/js/debug/build/compat/pdf_jpeg/pdf_jpeg.js';
const out=process.argv[2];if(!out)throw Error('output directory required');mkdirSync(out,{recursive:true});
const rows=[];
for(const name of ['rgb','gray','progressive','adobe-rgb','gray-adobe','exif6','cmyk','truncated','not-jpeg']) {
 for(const kind of (['rgb','gray','progressive','adobe-rgb','gray-adobe'].includes(name)?[0,1,2,3,4,5,6,7,8,10]:[0,7])) {
  const data=readFileSync(`compat/pdf_jpeg/fixtures/${name}.jpg`);
  const id=`${name}-${kind}`;writeFileSync(`${out}/${id}.pdf`,jpeg_pdf(data,kind));rows.push({id,name,kind,warnings:jpeg_warnings(data,kind)});
 }
}
const data=readFileSync('compat/pdf_jpeg/fixtures/rgb.jpg');writeFileSync(`${out}/missing-9.pdf`,jpeg_pdf(data,9));rows.push({id:'missing-9',name:'missing',kind:9,warnings:jpeg_warnings(data,9)});
for(const kind of [20,21,22,23]) { const a=readFileSync('compat/pdf_jpeg/fixtures/rgb.jpg'),b=readFileSync('compat/pdf_jpeg/fixtures/gray.jpg');const id=`extra-${kind}`;writeFileSync(`${out}/${id}.pdf`,jpeg_extra_pdf(a,b,kind));rows.push({id,name:'rgb',kind,warnings:jpeg_extra_warnings(a,b,kind)}); }
writeFileSync(`${out}/results.json`,JSON.stringify(rows,null,2));
