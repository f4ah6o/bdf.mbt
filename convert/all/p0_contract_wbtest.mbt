///|
fn p0_encrypted_pdf() -> Bytes {
  @base64.decode(
    "JVBERi0xLjcKMSAwIG9iago8PCAvVHlwZSAvQ2F0YWxvZyAvUGFnZXMgMiAwIFIgPj4KZW5kb2JqCjIgMCBvYmoKPDwgL1R5cGUgL1BhZ2VzIC9LaWRzIFszIDAgUl0gL0NvdW50IDEgPj4KZW5kb2JqCjMgMCBvYmoKPDwgL1R5cGUgL1BhZ2UgL1BhcmVudCAyIDAgUiAvTWVkaWFCb3ggWzAgMCAyMDAgMjAwXSAvUmVzb3VyY2VzIDw8IC9Gb250IDw8IC9GMSA1IDAgUiA+PiA+PiAvQ29udGVudHMgNCAwIFIgPj4KZW5kb2JqCjQgMCBvYmoKPDwgL0xlbmd0aCA0OSA+PgpzdHJlYW0K8gi39sx+ugui+3rbgzR1kMb5a0K9K6BvfB7q5hgtoOhLg4Pa8VUp+rDqD675L9g3KgplbmRzdHJlYW0KZW5kb2JqCjUgMCBvYmoKPDwgL1R5cGUgL0ZvbnQgL1N1YnR5cGUgL1R5cGUxIC9CYXNlRm9udCAvSGVsdmV0aWNhID4+CmVuZG9iago2IDAgb2JqCjw8IC9GaWx0ZXIgL1N0YW5kYXJkIC9WIDEgL1IgMiAvTGVuZ3RoIDQwIC9QIC00IC9PIDxjYjU4OWJhN2FiZTdmMDU1NmNmZDQwMWY0YzI2M2Y4ZDY0YTVhYWFkOWMyMGNjYjZkZTdlOTFhMDc1N2Y3YjM0PiAvVSA8NDRiM2QxYWMwMDZkZDY3MGFkZGM3MjUyMTg5MWU5MDMyM2E0MmM2ZGI2NTQwNWQ1YzYxYjhmOTZkN2RjNDlmYj4gPj4KZW5kb2JqCjcgMCBvYmoKPDwgL1RpdGxlIDwxOWEwOTY1NWFlY2NjYjg2NDdmNT4gPj4KZW5kb2JqCnhyZWYKMCA4CjAwMDAwMDAwMDAgNjU1MzUgZiAKMDAwMDAwMDAwOSAwMDAwMCBuIAowMDAwMDAwMDU4IDAwMDAwIG4gCjAwMDAwMDAxMTUgMDAwMDAgbiAKMDAwMDAwMDI0MSAwMDAwMCBuIAowMDAwMDAwMzQwIDAwMDAwIG4gCjAwMDAwMDA0MTAgMDAwMDAgbiAKMDAwMDAwMDYxNiAwMDAwMCBuIAp0cmFpbGVyCjw8IC9TaXplIDggL1Jvb3QgMSAwIFIgL0VuY3J5cHQgNiAwIFIgL0luZm8gNyAwIFIgL0lEIFs8MDEyMzQ1Njc4OWFiY2RlZj48MDEyMzQ1Njc4OWFiY2RlZj5dID4+CnN0YXJ0eHJlZgo2NjcKJSVFT0YK"[:],
  ) catch {
    _ => b""
  }
}


///|
test "P0 PDF params match direct API and unknown keys are ignored" {
  let data = p0_encrypted_pdf()
  let params : Map[String, String] = { "password": "secret", "title": "P0 title", "box": "media", "kind": "fixed", "no_text_index": "true", "no_share_prefix": "true", "unknown": "ignored" }
  let direct = @pdf.convert(data, password="secret", title="P0 title", box="media", no_text_index=true, no_share_prefix=true)
  let via = convert(data, format="pdf", params~)
  assert_eq(via.bdf, direct.bdf)
  assert_eq(via.summary, direct.summary)
  assert_eq(via.warnings, direct.warnings)
  let error = try { ignore(convert(data, format="pdf", params={ "password": "wrong" })); "" } catch { AllFailure(message) => message }
  assert_eq(error, "pdf: PDF password is incorrect")
  let missing = try { ignore(convert(data, format="pdf")); "" } catch { AllFailure(message) => message }
  assert_eq(missing, "pdf: PDF is encrypted and needs a password")
}

///|
test "P0 DOCX params preserve direct views pages and invalid values" {
  let data = office_fixture("docx")
  let params : Map[String, String] = { "title": "P0 title", "views": "pages", "pages": "1", "unknown": "ignored" }
  let direct = @docx.convert(data, title="P0 title", views="pages", pages="1")
  let via = convert(data, format="docx", params~)
  assert_eq(via.bdf, direct.bdf)
  assert_eq(via.warnings, direct.warnings)
  let error = try { ignore(convert(data, format="docx", params={ "views": "invalid" })); "" } catch { AllFailure(message) => message }
  assert_eq(error, "docx: invalid views: invalid")
}

///|
test "P0 PDF boolean params retain exact true interpretation" {
  let data = p0_encrypted_pdf()
  let via = convert(data, params={ "password": "secret", "no_text_index": "TRUE", "no_share_prefix": "1" })
  assert_eq(via.bdf, @pdf.convert(data, password="secret").bdf)
}

///|
test "P0 invalid known options retain direct validation" {
  let data = p0_encrypted_pdf()
  for (key, value, expected) in [("box", "invalid", "pdf: unknown PDF page box"), ("kind", "invalid", "pdf: unknown PDF view kind")] {
    let params : Map[String, String] = { "password": "secret" }
    params[key] = value
    let error = try { ignore(convert(data, format="pdf", params~)); "" } catch { AllFailure(message) => message }
    assert_eq(error, expected)
  }
  let docx = office_fixture("docx")
  let direct = try { ignore(@docx.convert(docx, pages="invalid")); "" } catch { @docx.DocxInvalid(message) => "docx: " + message; _ => "other" }
  let via = try { ignore(convert(docx, format="docx", params={ "pages": "invalid" })); "" } catch { AllFailure(message) => message }
  assert_eq(via, direct)
  assert_true(via != "")
}

///|
test "P0 DOCX view and page boundary matrix matches direct API" {
  let data = office_fixture("docx")
  for views in ["", "both", "pages", "scroll"] {
    for pages in ["", "1", "1-2", "2-", "-2", "99", "1,99", "1,1"] {
      let direct = @docx.convert(data, views~, pages~)
      let via = convert(data, format="docx", params={ "views": views, "pages": pages })
      assert_eq(via.bdf, direct.bdf, msg="views=" + views + " pages=" + pages)
      assert_eq(via.warnings, direct.warnings)
    }
  }
  for pages in ["0", "2-1", "invalid"] {
    let direct = try { ignore(@docx.convert(data, pages~)); "" } catch { @docx.DocxInvalid(message) => "docx: " + message; _ => "other" }
    let via = try { ignore(convert(data, format="docx", params={ "pages": pages })); "" } catch { AllFailure(message) => message }
    assert_eq(via, direct)
    assert_true(via != "")
  }
}
