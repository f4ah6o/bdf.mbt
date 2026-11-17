///|
test "DOCX hundred percent scale retains full document bytes" {
 let b="<w:p><w:pPr><w:tabs><w:tab w:val=\"right\" w:pos=\"1440\"/></w:tabs></w:pPr><w:r><w:rPr><w:sz w:val=\"20\"/><w:w w:val=\"100\"/></w:rPr><w:t>Normal 漢字</w:t><w:tab/><w:t>AB</w:t><w:br/><w:t>Next</w:t></w:r></w:p>"
 assert_eq(@core.sha256_hex(convert(docx_test_docx(b,DOCX_TEST_SECTION,[])).bdf),"80d3665ac31154443375da3bd34c2d66b6e830635808aef6d9132e572b303602")
}
