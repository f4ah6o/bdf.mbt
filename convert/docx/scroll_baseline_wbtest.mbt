///|
test "DOCX scroll mixed sizes share baseline" {
 let blocks = "<w:p><w:r><w:rPr><w:sz w:val=\"20\"/></w:rPr><w:t>A</w:t></w:r><w:r><w:rPr><w:sz w:val=\"40\"/></w:rPr><w:t>B</w:t></w:r></w:p>"
 let commands = docx_test_page_commands(convert(docx_test_docx(blocks, DOCX_TEST_SECTION, [])), "scroll", 0, "body")
 let mut a = -1.0
 let mut b = -1.0
 for c in commands { match c { FillText("A", _, y, _) => a=y; FillText("B", _, y, _) => b=y; _ => () } }
 assert_true(a>=0.0 && b>=0.0)
 assert_eq(a,b)
}
///|
test "DOCX scroll different rise does not merge" {
 let w = docx_mark_walker("<styles/>", "<body><p><r><rPr><sz val=\"20\"/></rPr><t>A</t></r><r><rPr><sz val=\"20\"/><position val=\"4\"/></rPr><t>B</t></r></p></body>")
 let p=w.paragraphs[0]
 let l=docx_layout_paragraph(p.items,p.props,200.0,0.0,docx_indent_mark_size(p),false)
 assert_eq(docx_scroll_merge(l.lines[0].items).length(),2)
}
///|
test "DOCX scroll script uses line baseline minus rise" {
 let blocks = "<w:p><w:r><w:rPr><w:sz w:val=\"20\"/></w:rPr><w:t>A</w:t></w:r><w:r><w:rPr><w:sz w:val=\"20\"/><w:vertAlign w:val=\"subscript\"/></w:rPr><w:t>2</w:t></w:r></w:p>"
 let commands = docx_test_page_commands(convert(docx_test_docx(blocks, DOCX_TEST_SECTION, [])), "scroll", 0, "body")
 let mut a = -1.0
 let mut b = -1.0
 for c in commands { match c { FillText("A", _, y, _) => a=y; FillText("2", _, y, _) => b=y; _ => () } }
 assert_true(a>=0.0 && b>=0.0)
 assert_true((b-a-0.8).abs()<0.0001)
}

///|
test "DOCX scroll shift merge and actual emitted positions" {
 for (mode, offset) in [("baseline", 0.0), ("superscript", 3.3), ("subscript", -0.8)] {
  for (pos, addition) in [("0", 0.0), ("4", 2.0), ("-4", -2.0)] {
   let b="<w:p><w:r><w:rPr><w:sz w:val=\"20\"/></w:rPr><w:t>A</w:t></w:r><w:r><w:rPr><w:sz w:val=\"20\"/><w:vertAlign w:val=\""+mode+"\"/><w:position w:val=\""+pos+"\"/></w:rPr><w:t>B</w:t></w:r></w:p>"
   let result=convert(docx_test_docx(b,DOCX_TEST_SECTION,[]))
   let commands=docx_test_page_commands(result,"scroll",0,"body")
   if mode=="baseline" && pos=="0" {
    assert_eq(docx_test_commands_text(commands),"AB")
   } else {
    let mut a=-1.0
    let mut b=-1.0
    for c in commands { match c { FillText("A",_,y,_)=>a=y; FillText("B",_,y,_)=>b=y; _=>() } }
    assert_true(a>=0.0 && b>=0.0)
    assert_true((a-b-offset-addition).abs()<0.0001)
   }
  }
 }
}

///|
test "DOCX scroll baseline changes preserve page bytes and uniform text bytes" {
 let uniform="<w:p><w:r><w:rPr><w:sz w:val=\"20\"/></w:rPr><w:t>Uniform text</w:t><w:br/><w:t>Next line</w:t></w:r></w:p>"
 let mixed="<w:p><w:r><w:rPr><w:sz w:val=\"20\"/></w:rPr><w:t>A</w:t></w:r><w:r><w:rPr><w:sz w:val=\"40\"/></w:rPr><w:t>B</w:t></w:r><w:r><w:rPr><w:sz w:val=\"20\"/><w:position w:val=\"4\"/></w:rPr><w:t>C</w:t></w:r></w:p>"
 assert_eq(@core.sha256_hex(convert(docx_test_docx(uniform,DOCX_TEST_SECTION,[])).bdf), "8a392d85cde9606d5e2802e7dc53a808ffba2633424fa0e4bb0c068784c4de5d")
 assert_eq(@core.sha256_hex(convert(docx_test_docx(mixed,DOCX_TEST_SECTION,[]),views="pages").bdf), "002fa760c4ff93ec9fa8578505c8fb81a7c26ed43ceaf8a20bb497281a98fcf3")
}

///|
test "DOCX scroll equal-rise merge preserves width and line geometry" {
 let w=docx_mark_walker("<styles/>","<body><p><r><rPr><sz val=\"20\"/><position val=\"4\"/></rPr><t>AB</t><br/><t>CD</t></r></p></body>")
 let p=w.paragraphs[0]
 let l=docx_layout_paragraph(p.items,p.props,200.0,0.0,docx_indent_mark_size(p),false)
 assert_eq(l.lines.length(),2)
 for line in l.lines {
  let merged=docx_scroll_merge(line.items)
  assert_eq(merged.length(),1)
  assert_eq(merged[0].rise,2.0)
  assert_eq(merged[0].advance,11.0)
  assert_eq(merged[0].x,0.0)
  assert_eq(line.height,12.0)
 }
}
