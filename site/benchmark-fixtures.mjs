// Deterministic, synthetic OOXML inputs. They are not the upstream fixtures.
import { deflateRawSync } from 'node:zlib';
import { mkdir, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const crcTable = Array.from({length: 256}, (_, n) => { for (let i = 0; i < 8; i++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; });
const crc32 = b => { let c = 0xffffffff; for (const x of b) c = crcTable[(c ^ x) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
export function zip(files) {
  const local = [], central = []; let offset = 0;
  for (const [path, text] of files) {
    const name = Buffer.from(path), data = Buffer.from(text), compressed = deflateRawSync(data), crc = crc32(data);
    const h = Buffer.alloc(30); h.writeUInt32LE(0x04034b50); h.writeUInt16LE(20,4); h.writeUInt16LE(8,8); h.writeUInt32LE(crc,14); h.writeUInt32LE(compressed.length,18); h.writeUInt32LE(data.length,22); h.writeUInt16LE(name.length,26);
    const c = Buffer.alloc(46); c.writeUInt32LE(0x02014b50); c.writeUInt16LE(20,4); c.writeUInt16LE(20,6); c.writeUInt16LE(8,10); c.writeUInt32LE(crc,16); c.writeUInt32LE(compressed.length,20); c.writeUInt32LE(data.length,24); c.writeUInt16LE(name.length,28); c.writeUInt32LE(offset,42);
    local.push(h,name,compressed); central.push(c,name); offset += h.length + name.length + compressed.length;
  }
  const directory = Buffer.concat(central), end = Buffer.alloc(22); end.writeUInt32LE(0x06054b50); end.writeUInt16LE(files.length,8); end.writeUInt16LE(files.length,10); end.writeUInt32LE(directory.length,12); end.writeUInt32LE(offset,16);
  return Buffer.concat([...local,directory,end]);
}
const relNs = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const rels = entries => `<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">${entries.map(([id,type,target]) => `<Relationship Id="${id}" Type="${relNs}/${type}" Target="${target}"/>`).join('')}</Relationships>`;
const types = entries => `<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>${entries.map(([part,type]) => `<Override PartName="/${part}" ContentType="application/vnd.openxmlformats-officedocument.${type}+xml"/>`).join('')}</Types>`;
export function fixtures() {
  const sheets = Array.from({length:4},(_,i)=>i+1), slides = Array.from({length:100},(_,i)=>i+1);
  const xlsx = [
    ['[Content_Types].xml', types([['xl/workbook.xml','spreadsheetml.sheet.main'], ...sheets.map(i=>[`xl/worksheets/sheet${i}.xml`,'spreadsheetml.worksheet'])])],
    ['_rels/.rels', rels([['rId1','officeDocument','xl/workbook.xml']])],
    ['xl/workbook.xml', `<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="${relNs}"><sheets>${sheets.map(i=>`<sheet name="Sheet${i}" sheetId="${i}" r:id="rId${i}"/>`).join('')}</sheets></workbook>`],
    ['xl/_rels/workbook.xml.rels', rels(sheets.map(i=>[`rId${i}`,'worksheet',`worksheets/sheet${i}.xml`]))],
    ...sheets.map(i=>[`xl/worksheets/sheet${i}.xml`, `<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>${Array.from({length:3000},(_,j)=>`<row r="${j+1}"><c r="A${j+1}" t="inlineStr"><is><t>Sheet${i} Row${j+1}</t></is></c></row>`).join('')}</sheetData></worksheet>`]),
  ];
  const pptx = [
    ['[Content_Types].xml', types([['ppt/presentation.xml','presentationml.presentation.main'], ...slides.map(i=>[`ppt/slides/slide${i}.xml`,'presentationml.slide'])])],
    ['_rels/.rels', rels([['rId1','officeDocument','ppt/presentation.xml']])],
    ['ppt/presentation.xml', `<p:presentation xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="${relNs}"><p:sldIdLst>${slides.map(i=>`<p:sldId id="${255+i}" r:id="rId${i}"/>`).join('')}</p:sldIdLst><p:sldSz cx="9144000" cy="6858000"/></p:presentation>`],
    ['ppt/_rels/presentation.xml.rels', rels(slides.map(i=>[`rId${i}`,'slide',`slides/slide${i}.xml`]))],
    ...slides.map(i=>[`ppt/slides/slide${i}.xml`, `<p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><p:cSld><p:spTree><p:sp><p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="6000000" cy="1000000"/></a:xfrm></p:spPr><p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>Slide ${i}</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:sld>`]),
  ];
  return {'many-sheets.xlsx':zip(xlsx), 'many-slides.pptx':zip(pptx)};
}
export async function writeFixtures(dir = resolve(import.meta.dirname,'benchmarks/fixtures')) { await mkdir(dir,{recursive:true}); for (const [name, bytes] of Object.entries(fixtures())) await writeFile(resolve(dir,name),bytes); }
if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) await writeFixtures();
