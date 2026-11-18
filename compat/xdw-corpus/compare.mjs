import {createHash} from 'node:crypto';
export const sha256 = x=>createHash('sha256').update(x).digest('hex');
export function firstDifference(a,b,path='$'){
  if(Object.is(a,b))return null;
  if(typeof a==='string'&&typeof b==='string'){const aa=Array.from(a),bb=Array.from(b);let i=0;while(i<aa.length&&i<bb.length&&aa[i]===bb[i])i++;return {path,codePointIndex:i,expected:aa.slice(i,i+48).join(''),actual:bb.slice(i,i+48).join('')};}
  if(typeof a!==typeof b||a===null||b===null||typeof a!=='object')return {path,expected:a??null,actual:b??null};
  if(Array.isArray(a)!==Array.isArray(b))return {path,reason:'type'};
  if(Array.isArray(a)){
    for(let i=0;i<Math.min(a.length,b.length);i++){const d=firstDifference(a[i],b[i],`${path}[${i}]`);if(d)return d;}
    return a.length===b.length?null:{path:`${path}.length`,expected:a.length,actual:b.length};
  }
  for(const k of [...new Set([...Object.keys(a),...Object.keys(b)])].sort()){
    if(!Object.hasOwn(a,k)||!Object.hasOwn(b,k))return {path:`${path}.${k}`,reason:'missing key',expected:a[k]??null,actual:b[k]??null};
    const d=firstDifference(a[k],b[k],`${path}.${k}`);if(d)return d;
  }return null;
}
// Canonicalize only binder/document Debug-string serialization, not text whitespace.
export function decodeQuoted(text){
  if(text[0] !== '"')throw Error('name must be quoted');let value='';let i=1;
  for(;i<text.length;i++){
    const c=text[i];if(c==='"')return {value,tail:text.slice(i+1)};
    if(c!=='\\'){value+=c;continue;}
    const e=text[++i];const simple={'n':'\n','r':'\r','t':'\t','0':'\0','\\':'\\','"':'"','b':'\b','f':'\f','/':'/'};
    if(Object.hasOwn(simple,e)){value+=simple[e];continue;}
    if(e==='u'){
      if(text[i+1]==='{'){const end=text.indexOf('}',i+2);const hex=text.slice(i+2,end);if(end<0||!/^[0-9a-fA-F]{1,6}$/.test(hex))throw Error('invalid Rust Unicode escape');const cp=parseInt(hex,16);if(cp>0x10ffff||(cp>=0xd800&&cp<=0xdfff))throw Error('invalid Unicode scalar');value+=String.fromCodePoint(cp);i=end;}
      else {const hex=text.slice(i+1,i+5);if(!/^[0-9a-fA-F]{4}$/.test(hex))throw Error('invalid JSON Unicode escape');value+=String.fromCharCode(parseInt(hex,16));i+=4;}
      continue;
    }
    throw Error('unrecognized quoted name escape');
  }throw Error('unterminated quoted name');
}
export function parsePages(text){return text.replace(/\r\n/g,'\n').replace(/\n$/,'').split('\n').map(line=>{
  const m=/^(binder |  document \d+ )/.exec(line);if(!m)return line;
  const q=decodeQuoted(line.slice(m[0].length));return m[0]+JSON.stringify(q.value)+q.tail;
});}
export function parseRender(text){
  return text.trimEnd().split('\n').map(line=>{
    const m=/^page (\d+): (\{.*?\}) clips (\d+) images (\d+) skipped (\{.*?\})(?: hidden (\d+))?$/.exec(line);
    if(!m)throw Error('unrecognized pinned render output');
    const counts=JSON.parse(m[2]),skipped=JSON.parse(m[5]);
    if(Object.keys(counts).some(k=>!['fill','stroke','text','image'].includes(k)))throw Error('unknown render record kind');
    return {page:Number(m[1]),counts,clips:Number(m[3]),images:Number(m[4]),skipped,hidden:Number(m[6]??0)};
  });
}
export function parseText(text,count){
  const lines=text.replace(/\r\n/g,'\n').replace(/\n$/,'').split('\n');const pages=[];let current=null;
  for(const line of lines){const m=/^--- page (\d+)$/.exec(line);if(m){if(Number(m[1])!==pages.length+1)throw Error('nonsequential text pages');current=[];pages.push(current);}else{if(line.startsWith('--- page ')||!current)throw Error('unreadable or malformed text output');current.push(line);}}
  if(pages.length!==count)throw Error('text page count mismatch');return pages.map(p=>p.join('\n'));
}
export function compareChannels(oracle,candidate){
  const expected={pages:parsePages(oracle.pages),render:parseRender(oracle.render).map(({page,counts})=>({page,counts})),text:parseText(oracle.text,parseRender(oracle.render).length)};
  const channels={};for(const key of ['pages','render','text']){const diff=firstDifference(expected[key],key==='pages'?parsePages(candidate[key].join('\n')):candidate[key],`$.${key}`);channels[key]={status:diff?'DIFF':'PASS',firstDifference:diff};}
  return {compared:['pages.metadataLines','render.drawingKindCounts','text.includeHiddenLayoutText'],uncompared:['render.clipGeometry','render.clipCount','render.imageResourceCount','render.imagePayload','render.skippedRecords','render.hiddenCharacterCount','render.operationGeometry','render.operationOrder','pixels'],status:Object.values(channels).every(x=>x.status==='PASS')?'PASS':'DIFF',channels,upstreamRender:parseRender(oracle.render),textContract:'include-hidden drawing order and geometric line/space thresholds; BDF total advance substitutes for unavailable per-character xs endpoint',diagnostics:{rawBdfRender:candidate.rawRender??null,indexTextDifference:oracle.visibleText&&candidate.indexText?firstDifference(parseText(oracle.visibleText,expected.text.length),candidate.indexText,'$.visibleTextVsBdfIndex'):null},candidateWarnings:candidate.warnings??[],limitations:['render compares drawing-kind counts, not geometry/pixels or image payloads','clip/image-resource/skipped/hidden counters have no equivalent BDF representation and are retained only as diagnostics','pages diagnostic bridge does not implement upstream signature description lines']};
}
