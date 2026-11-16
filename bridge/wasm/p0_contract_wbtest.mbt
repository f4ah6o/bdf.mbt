///|
fn p0_encrypted_pdf() -> Bytes {
  @base64.decode(
    "JVBERi0xLjcKMSAwIG9iago8PCAvVHlwZSAvQ2F0YWxvZyAvUGFnZXMgMiAwIFIgPj4KZW5kb2JqCjIgMCBvYmoKPDwgL1R5cGUgL1BhZ2VzIC9LaWRzIFszIDAgUl0gL0NvdW50IDEgPj4KZW5kb2JqCjMgMCBvYmoKPDwgL1R5cGUgL1BhZ2UgL1BhcmVudCAyIDAgUiAvTWVkaWFCb3ggWzAgMCAyMDAgMjAwXSAvUmVzb3VyY2VzIDw8IC9Gb250IDw8IC9GMSA1IDAgUiA+PiA+PiAvQ29udGVudHMgNCAwIFIgPj4KZW5kb2JqCjQgMCBvYmoKPDwgL0xlbmd0aCA0OSA+PgpzdHJlYW0K8gi39sx+ugui+3rbgzR1kMb5a0K9K6BvfB7q5hgtoOhLg4Pa8VUp+rDqD675L9g3KgplbmRzdHJlYW0KZW5kb2JqCjUgMCBvYmoKPDwgL1R5cGUgL0ZvbnQgL1N1YnR5cGUgL1R5cGUxIC9CYXNlRm9udCAvSGVsdmV0aWNhID4+CmVuZG9iago2IDAgb2JqCjw8IC9GaWx0ZXIgL1N0YW5kYXJkIC9WIDEgL1IgMiAvTGVuZ3RoIDQwIC9QIC00IC9PIDxjYjU4OWJhN2FiZTdmMDU1NmNmZDQwMWY0YzI2M2Y4ZDY0YTVhYWFkOWMyMGNjYjZkZTdlOTFhMDc1N2Y3YjM0PiAvVSA8NDRiM2QxYWMwMDZkZDY3MGFkZGM3MjUyMTg5MWU5MDMyM2E0MmM2ZGI2NTQwNWQ1YzYxYjhmOTZkN2RjNDlmYj4gPj4KZW5kb2JqCjcgMCBvYmoKPDwgL1RpdGxlIDwxOWEwOTY1NWFlY2NjYjg2NDdmNT4gPj4KZW5kb2JqCnhyZWYKMCA4CjAwMDAwMDAwMDAgNjU1MzUgZiAKMDAwMDAwMDAwOSAwMDAwMCBuIAowMDAwMDAwMDU4IDAwMDAwIG4gCjAwMDAwMDAxMTUgMDAwMDAgbiAKMDAwMDAwMDI0MSAwMDAwMCBuIAowMDAwMDAwMzQwIDAwMDAwIG4gCjAwMDAwMDA0MTAgMDAwMDAgbiAKMDAwMDAwMDYxNiAwMDAwMCBuIAp0cmFpbGVyCjw8IC9TaXplIDggL1Jvb3QgMSAwIFIgL0VuY3J5cHQgNiAwIFIgL0luZm8gNyAwIFIgL0lEIFs8MDEyMzQ1Njc4OWFiY2RlZj48MDEyMzQ1Njc4OWFiY2RlZj5dID4+CnN0YXJ0eHJlZgo2NjcKJSVFT0YK"[:],
  ) catch {
    _ => b""
  }
}


///|
test "P0 PDF bridge keeps old keys and adds source result fields" {
  let data = p0_encrypted_pdf()
  let result = wasm_pdf(@base64.encode(data), "secret")
  let direct = @pdf_convert.convert(data, password="secret")
  let expected = Json::object({
    "ok": Json::boolean(true), "pages": Json::number(1),
    "bdf": Json::string(@base64.encode(direct.bdf)),
    "summary": Json::string(direct.summary), "warnings": warnings_json(direct.warnings),
  }).stringify()
  assert_eq(@json.parse(result), @json.parse(expected))
}

///|
test "P0 PDF diagnostics never reflect unknown exception secrets" {
  assert_eq(pdf_error_message("PDF password is incorrect"), "PDF のパスワードが正しくありません")
  assert_eq(pdf_error_message("PDF password is incorrect SECRET https://private/file"), "PDF を変換できませんでした")
  assert_eq(wasm_pdf(@base64.encode(b"%PDF-SECRET filename password body"), "SECRET"), error_json("PDF を変換できませんでした"))
  assert_eq(wasm_pdf(@base64.encode(p0_encrypted_pdf()), "wrong SECRET"), error_json("PDF のパスワードが正しくありません"))
  assert_eq(wasm_pdf(@base64.encode(p0_encrypted_pdf()), ""), error_json("PDF のパスワードが必要です"))
  assert_eq(wasm_pdf("!SECRET", "SECRET"), error_json("base64 を読み取れませんでした"))
}
