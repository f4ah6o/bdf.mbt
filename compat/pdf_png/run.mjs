import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {png_pdf,png_warnings} from '../../_build/js/debug/build/compat/pdf_png/pdf_png.js';
const out=process.argv[2];if(!out)throw Error('output directory required');mkdirSync(out,{recursive:true});const rows=[];
for(const item of JSON.parse(readFileSync('compat/pdf_png/fixtures/manifest.json'))) {
 const kinds=item.accepted&&['rgba-filter4','grayalpha-filter4','indexed-filter4'].includes(item.name)?[0,1,2,3,4,5,6,7,8,10]:[0];
 for(const kind of kinds){const data=readFileSync(`compat/pdf_png/fixtures/${item.name}.png`),id=`${item.name}-${kind}`;writeFileSync(`${out}/${id}.pdf`,png_pdf(data,kind));rows.push({...item,id,kind,warnings:png_warnings(data,kind)});}
}
writeFileSync(`${out}/results.json`,JSON.stringify(rows,null,2));
