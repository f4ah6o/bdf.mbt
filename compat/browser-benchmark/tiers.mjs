import assert from 'node:assert/strict';
import {deflateSync, crc32} from 'node:zlib';
import {createHash} from 'node:crypto';
import {zip} from '../../site/benchmark-fixtures.mjs';

const ns='http://schemas.openxmlformats.org';
const w=ns+'/wordprocessingml/2006/main', wp=ns+'/drawingml/2006/wordprocessingDrawing';
const a=ns+'/drawingml/2006/main', pic=ns+'/drawingml/2006/picture';
const p=ns+'/presentationml/2006/main', r=ns+'/officeDocument/2006/relationships';
const types=rows=>'<Types xmlns="'+ns+'/package/2006/content-types">'+
  '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'+
  '<Default Extension="png" ContentType="image/png"/>'+
  rows.map(([part,type])=>'<Override PartName="/'+part+'" ContentType="application/vnd.openxmlformats-officedocument.'+type+'+xml"/>').join('')+'</Types>';
const rels=rows=>'<Relationships xmlns="'+ns+'/package/2006/relationships">'+
  rows.map(([id,type,to])=>'<Relationship Id="'+id+'" Type="'+r+'/'+type+'" Target="'+to+'"/>').join('')+'</Relationships>';

export const tiers={
  medium:{ pages:24, unique:4, width:256, height:192 },
  large:{ pages:72, unique:12, width:384, height:288 },
};
const colors=[
  [195,34,86],[38,170,104],[64,87,212],[221,136,30],
  [174,62,217],[34,181,190],[226,72,65],[85,153,37],
  [62,59,173],[147,103,33],[204,73,151],[29,105,156],
];
const be=n=>{const b=Buffer.alloc(4);b.writeUInt32BE(n);return b;};
function pngChunk(name,value) {
  const pref=Buffer.from(name), content=Buffer.concat([pref,value]);
  return Buffer.concat([be(value.length),content,be(crc32(content))]);
}
function image(width,height,index) {
  const color=colors[index];
  const rgb=Buffer.alloc(width*height*3);
  const scan=Buffer.alloc(height*(1+width*3));
  let state=(0xbd1026ee^(index*1028137))>>>0;
  for(let y=0;y<height;y++)for(let x=0;x<width;x++){
    state=(Math.imul(1664525,state)+1013904223)>>>0;
    const sentinel=x>=width/4&&x<width*3/4&&y>=height/4&&y<height*3/4;
    for(let c=0;c<3;c++){
      const gradient=(Math.floor(x*(c+1)/5)+Math.floor(y*(index%5+1)/6)+color[c])%256;
      const noise=(state>>>(c*8+3))&31;
      const component=sentinel?color[c]:(gradient+noise)&255;
      rgb[(y*width+x)*3+c]=component;
      scan[y*(1+width*3)+1+x*3+c]=component;
    }
  }
  const ihdr=Buffer.concat([be(width),be(height),Buffer.from([8,2,0,0,0])]);
  return {color,png:Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),pngChunk('IHDR',ihdr),
    pngChunk('IDAT',deflateSync(scan,{level:6})),pngChunk('IEND',Buffer.alloc(0))]),
    pdfRgb:deflateSync(rgb,{level:6})};
}

function pdf(cfg,art) {
  const kids=Array.from({length:cfg.pages},(_,i)=>(3+i*2)+' 0 R').join(' ');
  const objects=[Buffer.from('<< /Type /Catalog /Pages 2 0 R >>'),
    Buffer.from('<< /Type /Pages /Kids ['+kids+'] /Count '+cfg.pages+' >>')];
  const stream=(dict,payload)=>Buffer.concat([Buffer.from('<< '+dict+' /Length '+payload.length+' >>\nstream\n'),payload,Buffer.from('\nendstream')]);
  for(let i=0;i<cfg.pages;i++){
    const imageId=3+2*cfg.pages+i%cfg.unique;
    objects.push(Buffer.from('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 396 306] /Resources << /XObject << /I '+imageId+' 0 R >> >> /Contents '+(4+i*2)+' 0 R >>'));
    objects.push(stream('',Buffer.from('0.12 0.12 0.12 rg\n24 '+(255-i%31)+' '+(135+i%61)+' 4 re f\nq\n216 0 0 162 36 66 cm\n/I Do\nQ\n')));
  }
  for(const item of art)objects.push(stream('/Type /XObject /Subtype /Image /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Width '+cfg.width+' /Height '+cfg.height,item.pdfRgb));
  const blocks=[Buffer.from('%PDF-1.4\n%'),Buffer.from([254,255,170,171,10])];
  let size=blocks.reduce((n,b)=>n+b.length,0); const xref=[];
  objects.forEach((b,i)=>{
    xref.push(String(size).padStart(10,'0')+' 00000 n \n');
    const wrapped=Buffer.concat([Buffer.from((i+1)+' 0 obj\n'),b,Buffer.from('\nendobj\n')]);
    blocks.push(wrapped);size+=wrapped.length;
  });
  blocks.push(Buffer.from('xref\n0 '+(objects.length+1)+'\n0000000000 65535 f \n'+xref.join('')+
    'trailer\n<< /Root 1 0 R /Size '+(objects.length+1)+' >>\nstartxref\n'+size+'\n%%EOF\n'));
  return Buffer.concat(blocks);
}

function docx(cfg,art) {
  const names=art.map((_,i)=>'media/image'+(i+1)+'.png');
  const content=Array.from({length:cfg.pages},(_,i)=>{
    const title='<w:p><w:pPr>'+(i?'<w:pageBreakBefore/>':'')+
      '<w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="exact"/></w:pPr><w:r><w:t>Page '+(i+1)+'</w:t></w:r></w:p>';
    const image='<w:p><w:pPr><w:spacing w:before="0" w:after="0" w:line="3360" w:lineRule="exact"/></w:pPr>'+
      '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="2743200" cy="2057400"/>'+
      '<wp:docPr id="'+(i+1)+'" name="Inline picture"/><a:graphic><a:graphicData uri="'+pic+'"><pic:pic>'+
      '<pic:nvPicPr><pic:cNvPr id="0" name="Embedded RGB"/><pic:cNvPicPr/></pic:nvPicPr>'+
      '<pic:blipFill><a:blip r:embed="im'+(i%cfg.unique+1)+'"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'+
      '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="2743200" cy="2057400"/></a:xfrm>'+
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>';
    return title+image;
  }).join('');
  const body='<w:document xmlns:w="'+w+'" xmlns:wp="'+wp+'" xmlns:a="'+a+'" xmlns:pic="'+pic+'" xmlns:r="'+r+'"><w:body>'+content+
    '<w:sectPr><w:pgSz w:w="8640" w:h="8640"/><w:pgMar w:top="720" w:right="720" w:bottom="720" w:left="720"/></w:sectPr></w:body></w:document>';
  return zip([
    ['[Content_Types].xml',types([['word/document.xml','wordprocessingml.document.main']])],
    ['_rels/.rels',rels([['rId1','officeDocument','word/document.xml']])],
    ['word/document.xml',body],['word/_rels/document.xml.rels',rels(names.map((name,i)=>['im'+(i+1),'image',name]))],
    ...names.map((name,i)=>['word/'+name,art[i].png]),
  ]);
}

function pptx(cfg,art) {
  const ids=Array.from({length:cfg.pages},(_,i)=>i+1);
  const slidePath=i=>'ppt/slides/slide'+i+'.xml';
  const slide=i=>'<p:sld xmlns:p="'+p+'" xmlns:a="'+a+'" xmlns:r="'+r+'"><p:cSld><p:spTree>'+
    '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'+
    '<p:spPr><a:xfrm><a:off x="508000" y="254000"/><a:ext cx="5000000" cy="635000"/></a:xfrm></p:spPr>'+
    '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>Slide '+i+'</a:t></a:r></a:p></p:txBody></p:sp>'+
    '<p:pic><p:nvPicPr><p:cNvPr id="3" name="Embedded RGB"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr>'+
    '<p:blipFill><a:blip r:embed="img"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'+
    '<p:spPr><a:xfrm><a:off x="762000" y="1270000"/><a:ext cx="2743200" cy="2057400"/></a:xfrm>'+
    '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic></p:spTree></p:cSld></p:sld>';
  return zip([
    ['[Content_Types].xml',types([['ppt/presentation.xml','presentationml.presentation.main'],...ids.map(i=>[slidePath(i),'presentationml.slide'])])],
    ['_rels/.rels',rels([['rId1','officeDocument','ppt/presentation.xml']])],
    ['ppt/presentation.xml','<p:presentation xmlns:p="'+p+'" xmlns:r="'+r+'"><p:sldIdLst>'+
      ids.map(i=>'<p:sldId id="'+(255+i)+'" r:id="rId'+i+'"/>').join('')+'</p:sldIdLst><p:sldSz cx="9144000" cy="6858000"/></p:presentation>'],
    ['ppt/_rels/presentation.xml.rels',rels(ids.map(i=>['rId'+i,'slide','slides/slide'+i+'.xml']))],
    ...ids.flatMap(i=>[[slidePath(i),slide(i)],
      ['ppt/slides/_rels/slide'+i+'.xml.rels',rels([['img','image','../media/image'+((i-1)%cfg.unique+1)+'.png']])]]),
    ...art.map((item,i)=>['ppt/media/image'+(i+1)+'.png',item.png]),
  ]);
}

export function tierCases(tier){
  const cfg=tiers[tier]; assert.ok(cfg);
  const expanded=cfg.width*cfg.height*cfg.pages*4; // bound *all* placements, including reuse
  assert.ok(expanded<=32*2**20,'decoded-placement safety cap');
  const art=Array.from({length:cfg.unique},(_,i)=>image(cfg.width,cfg.height,i));
  assert.equal(new Set(art.map(x=>createHash('sha256').update(x.png).digest('hex'))).size,cfg.unique);
  const verifyPages=new Set([0,cfg.pages>>1,cfg.pages-1,...Array.from({length:cfg.unique},(_,i)=>i)]);
  const cases={};
  for(const [type,build,size,prefix,id] of [['pdf',pdf,[396,306],null,'pages'],
    ['docx',docx,[432,432],'Page','pages'],['pptx',pptx,[720,540],'Slide','slides']]){
    const bytes=build(cfg,art);
    assert.ok(bytes.length<=8*2**20,'input safety cap');
    const marks=[...verifyPages].sort((x,y)=>x-y).map(i=>({i,title:prefix?prefix+' '+(i+1):null,color:art[i%cfg.unique].color}));
    cases[tier+'.'+type]={bytes,plan:{tier,type,view:id,pages:cfg.pages,width:size[0],height:size[1],
      embeddedImages:cfg.unique,imageWidth:cfg.width,imageHeight:cfg.height,expanded,matches:marks}};
  }
  return cases;
}

// Validate every documented marker rather than treating aggregate ink as an
// equivalence proof. Qualification has no timing data.
export function requireImageGeometry(sides,plan){
  const position={pdf:[90,119],pptx:[114,141],docx:[90,null]}[plan.type];
  assert.ok(position);
  for(const key of ['go','moon']){
    const marks=sides[key].ink;
    assert.equal(marks.length,plan.matches.length);
    for(let idx=0;idx<marks.length;idx++){
      const {page,count,box,canvas}=marks[idx];
      assert.equal(page,plan.matches[idx].i);
      assert.deepEqual(canvas,[plan.width,plan.height]);
      assert.ok(Number.isSafeInteger(count)&&count>=32,'missing rendered image sentinel');
      assert.ok(box.length===4&&box.every(Number.isSafeInteger));
      const [x,y,w,h]=box;
      assert.ok(x===position[0] && (position[1]===null || y===position[1]),'unexpected marker position');
      assert.ok(w===108 && h===80 && y>=0 && x+w<=plan.width && y+h<=plan.height,'unexpected marker size or boundary');
    }
  }
  assert.deepEqual(sides.go.ink.map(x=>x.box),sides.moon.ink.map(x=>x.box),'rendered image marker positions differ');
}
