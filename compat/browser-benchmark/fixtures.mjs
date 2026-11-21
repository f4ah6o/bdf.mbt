import {zip} from '../../site/benchmark-fixtures.mjs';

const ns = 'http://schemas.openxmlformats.org';
const w = ns + '/wordprocessingml/2006/main';
const p = ns + '/presentationml/2006/main';
const a = ns + '/drawingml/2006/main';
const r = ns + '/officeDocument/2006/relationships';
const types = rows => '<Types xmlns="' + ns + '/package/2006/content-types">' +
  '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>' +
  rows.map(([part, type]) => '<Override PartName="/' + part + '" ContentType="application/vnd.openxmlformats-officedocument.' + type + '+xml"/>').join('') + '</Types>';
const rels = rows => '<Relationships xmlns="' + ns + '/package/2006/relationships">' +
  rows.map(([id, type, target]) => '<Relationship Id="' + id + '" Type="' + r + '/' + type + '" Target="' + target + '"/>').join('') + '</Relationships>';

function pdf() {
  const pages = ['1 0 0 rg\n20 25 32 40 re\nf\n', '0 0 1 rg\n70 25 32 40 re\nf\n'];
  const objects = ['<< /Type /Catalog /Pages 2 0 R >>', '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>',
    ...pages.map((_, i) => '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 150 100] /Resources <<>> /Contents ' + (i+5) + ' 0 R >>'),
    ...pages.map(body => '<< /Length ' + body.length + ' >>\nstream\n' + body + 'endstream')];
  let bytes = '%PDF-1.4\n';
  const offsets = objects.map((body,i) => {
    const at = bytes.length;
    bytes += (i+1) + ' 0 obj\n' + body + '\nendobj\n';
    return String(at).padStart(10,'0') + ' 00000 n \n';
  });
  return Buffer.from(bytes + 'xref\n0 7\n0000000000 65535 f \n' + offsets.join('') +
    'trailer\n<< /Root 1 0 R /Size 7 >>\nstartxref\n' + bytes.length + '\n%%EOF\n');
}

function docx() {
  const line = '<w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="exact"/>';
  const para = (text, br='') => '<w:p><w:pPr>' + br + line + '</w:pPr><w:r><w:t>' + text + '</w:t></w:r></w:p>';
  const doc = '<w:document xmlns:w="' + w + '"><w:body>' +
    para('FirstPageInk') + para('SecondPageLead', '<w:pageBreakBefore/>') +
    '<w:sectPr><w:pgSz w:w="8640" w:h="8640"/><w:pgMar w:top="720" w:right="720" w:bottom="720" w:left="720"/></w:sectPr></w:body></w:document>';
  return zip([
    ['[Content_Types].xml', types([['word/document.xml','wordprocessingml.document.main']])],
    ['_rels/.rels', rels([['rId1','officeDocument','word/document.xml']])], ['word/document.xml',doc],
  ]);
}

function pptx() {
  const ids = [1,2];
  const slide = i => '<p:sld xmlns:p="' + p + '" xmlns:a="' + a + '"><p:cSld><p:spTree><p:sp>' +
    '<p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>' +
    '<p:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="6000000" cy="1000000"/></a:xfrm></p:spPr>' +
    '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>Slide ' + i + '</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:sld>';
  return zip([
    ['[Content_Types].xml',types([['ppt/presentation.xml','presentationml.presentation.main'],...ids.map(i=>['ppt/slides/slide'+i+'.xml','presentationml.slide'])])],
    ['_rels/.rels',rels([['rId1','officeDocument','ppt/presentation.xml']])],
    ['ppt/presentation.xml','<p:presentation xmlns:p="' + p + '" xmlns:r="' + r + '"><p:sldIdLst>' +
      ids.map(i=>'<p:sldId id="'+(255+i)+'" r:id="rId'+i+'"/>').join('') + '</p:sldIdLst><p:sldSz cx="9144000" cy="6858000"/></p:presentation>'],
    ['ppt/_rels/presentation.xml.rels',rels(ids.map(i=>['rId'+i,'slide','slides/slide'+i+'.xml']))],
    ...ids.map(i=>['ppt/slides/slide'+i+'.xml',slide(i)]),
  ]);
}

export const fixtureBytes = () => ({'pair.pdf':pdf(), 'pair.docx':docx(), 'pair.pptx':pptx()});
export const expectedViews = {
  'pair.pdf': [{id:'pages',sizes:[[150,100],[150,100]],index:[]}],
  'pair.docx': [{id:'pages',sizes:[[432,432],[432,432]],index:[[0,'FirstPageInk'],[1,'SecondPageLead']]},
    {id:'scroll',sizes:[[432,96]],index:[[0,'FirstPageInk'],[0,'SecondPageLead']]}],
  'pair.pptx': [{id:'slides',sizes:[[720,540],[720,540]],index:[[0,'Slide 1'],[1,'Slide 2']]}],
};
