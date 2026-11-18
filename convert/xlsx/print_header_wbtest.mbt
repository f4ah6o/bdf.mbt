///|
fn print_hf_test_style() -> XlsxPrintHfStyle {
  {
    family: "Arial",
    east_asian: "Arial",
    size: 11,
    bold: false,
    italic: false,
    underline: "",
    strike: false,
    vertical: "",
    color: 255U,
  }
}

///|
fn print_hf_text(lines : Array[Array[XlsxPrintHfRun]]) -> String {
  lines.map(runs => runs.map(run => run.text).join("")).join("\n")
}

///|
test "XLSX header/footer first and even precedence has no empty fallback" {
  let hf = xlsx_read_print_hf(
    "<worksheet><headerFooter differentFirst=\"1\" differentOddEven=\"1\" scaleWithDoc=\"0\"><oddHeader>odd</oddHeader><oddFooter>footer</oddFooter><evenHeader>even</evenHeader><firstHeader>first_x000a_line</firstHeader><firstFooter/></headerFooter></worksheet>",
  )
  assert_eq(hf.codes(6, 6), ("first\nline", ""))
  assert_eq(hf.codes(8, 6), ("even", ""))
  assert_eq(hf.codes(7, 6), ("odd", "footer"))
  assert_false(hf.scale_with_document)
  assert_true(hf.align_with_margins)
}

///|
test "XLSX header codes deterministic values and style reset" {
  let (sections, picture) = xlsx_print_hf_sections(
    "&L&Bbold&C&A &F &D &T &Z&R&P / &N &P+2 &P-1 && &G",
    print_hf_test_style(),
    1.0,
    5,
    6,
    "Areas",
    "print.xlsx",
    "",
    "",
  )
  assert_eq(print_hf_text(sections[0]), "bold")
  assert_true(sections[0][0][0].style.bold)
  assert_eq(print_hf_text(sections[1]), "Areas print.xlsx   ")
  assert_false(sections[1][0][0].style.bold)
  assert_eq(print_hf_text(sections[2]), "5 / 6 7 4 & ")
  assert_true(picture)
}

///|
test "XLSX header font size color decorations and newline syntax" {
  let (sections, _) = xlsx_print_hf_sections(
    "&C&14big&Kff0000red&Uunder&Uplain\n&\"Serif,Bold Italic\"font",
    print_hf_test_style(),
    0.5,
    1,
    1,
    "",
    "",
    "",
    "",
  )
  assert_eq(sections[1][0][0].style.size, 7.0)
  assert_eq(sections[1][0][1].style.color, 0xff0000ffU)
  assert_eq(sections[1][0][2].style.underline, "single")
  assert_eq(sections[1][0][3].style.underline, "")
  assert_eq(sections[1][1][0].style.family, "Serif")
  assert_true(sections[1][1][0].style.bold)
  assert_true(sections[1][1][0].style.italic)
  let (limited, _) = xlsx_print_hf_sections(
    "x".repeat(5000),
    print_hf_test_style(),
    1.0,
    1,
    1,
    "",
    "",
    "",
    "",
  )
  assert_eq(print_hf_text(limited[1]).length(), 4096)
}
