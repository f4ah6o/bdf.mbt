///|
test "DOCX run scale applies before letter spacing" {
 let w=docx_mark_walker("<styles/>","<body><p><r><rPr><sz val=\"20\"/><w val=\"50\"/><spacing val=\"40\"/></rPr><t>AA</t></r></p></body>")
 let p=w.paragraphs[0]
 assert_eq(p.items[0].props.scale,0.5)
 let l=docx_layout_paragraph(p.items,p.props,200.0,0.0,docx_indent_mark_size(p),false)
 let runs=docx_merge_line_items(l.lines[0].items)
 assert_eq(runs[0].advance,9.5)
}
///|
test "DOCX run scale affects wrapping" {
 let w=docx_mark_walker("<styles/>","<body><p><r><rPr><sz val=\"20\"/><w val=\"50\"/></rPr><t>AA</t></r></p></body>")
 let p=w.paragraphs[0]
 let l=docx_layout_paragraph(p.items,p.props,6.0,0.0,docx_indent_mark_size(p),false)
 assert_eq(l.lines.length(),1)
}
///|
test "DOCX mixed scaling keeps distinct drawing runs" {
 let w=docx_mark_walker("<styles/>","<body><p><r><rPr><sz val=\"20\"/><w val=\"50\"/></rPr><t>A</t></r><r><rPr><sz val=\"20\"/></rPr><t>B</t></r></p></body>")
 let p=w.paragraphs[0]
 let l=docx_layout_paragraph(p.items,p.props,200.0,0.0,docx_indent_mark_size(p),false)
 assert_eq(docx_merge_line_items(l.lines[0].items).length(),2)
}

///|
test "DOCX run scale preserves baseline and applies spacing after scale" {
 for (xml, scale) in [("50",0.5),("100",1.0),("200",2.0)] {
  for (gapxml,gap) in [("40",2.0),("-20",-1.0),("0",0.0)] {
   let w=docx_mark_walker("<styles/>","<body><p><r><rPr><sz val=\"20\"/><w val=\""+xml+"\"/><spacing val=\""+gapxml+"\"/></rPr><t>A漢𠮷</t></r></p></body>")
   let p=w.paragraphs[0]
   let l=docx_layout_paragraph(p.items,p.props,200.0,0.0,docx_indent_mark_size(p),false)
   assert_eq(l.lines.length(),1)
   assert_eq(l.lines[0].height,12.0)
   let merged=docx_merge_line_items(l.lines[0].items)
   assert_eq(merged.length(),1)
   assert_eq(merged[0].advance,(5.5*scale+gap)+(10.0*scale+gap)+(10.0*scale+gap))
   assert_eq(merged[0].size,10.0)
   assert_eq(merged[0].rise,0.0)
   assert_eq(merged[0].text,"A漢𠮷")
  }
 }
}

///|
test "DOCX scaled runs align right center decimal tabs" {
 for alignment in ["right","center","decimal"] {
  let w=docx_mark_walker("<styles/>","<body><p><pPr><tabs><tab val=\""+alignment+"\" pos=\"1440\"/></tabs></pPr><r><tab/></r><r><rPr><sz val=\"20\"/><w val=\"50\"/><spacing val=\"40\"/></rPr><t>12.34</t></r></p></body>")
  let p=w.paragraphs[0]
  let l=docx_layout_paragraph(p.items,p.props,200.0,0.0,docx_indent_mark_size(p),false)
  let items=l.lines[0].items
  if alignment=="decimal" {
   assert_eq(items.filter(fn(i){i.text=="."})[0].x,72.0)
  } else {
   let first=items[0]
   let last=items[items.length()-1]
   let end=last.x+last.advance
   assert_eq(if alignment=="right" {end} else {(first.x+end)/2.0},72.0)
  }
 }
}

///|
test "DOCX pages and scroll retain distinct scaled drawing runs" {
 let b="<w:p><w:r><w:rPr><w:sz w:val=\"20\"/><w:w w:val=\"50\"/></w:rPr><w:t>A</w:t></w:r><w:r><w:rPr><w:sz w:val=\"20\"/></w:rPr><w:t>B</w:t></w:r></w:p>"
 let result=convert(docx_test_docx(b,DOCX_TEST_SECTION,[]))
 for view in ["pages","scroll"] {
  let cmds=docx_test_page_commands(result,view,0,"body")
  let mut aw=-1.0
  let mut bw=-1.0
  let mut ay=-1.0
  let mut by=-1.0
  for c in cmds { match c { FillText("A",_,y,width)=>{aw=width;ay=y};FillText("B",_,y,width)=>{bw=width;by=y};_=>() } }
  assert_eq(aw,2.75)
  assert_eq(bw,5.5)
  assert_eq(ay,by)
  assert_eq(docx_test_commands_text(cmds),"AB")
 }
}
