///|
// A synthetic workbook with a 6.5-unit column: A1 is shrink-to-fit text and
// A2 is a General number. It uses the Metrics Fixture face declared in
// font_metrics_wbtest.mbt; that face has 0.6em letters and 0.5em digits.
let fit_metrics_workbook = "UEsDBBQAAAAIAAAAIVxVm1sOiQAAANYAAAAPAAAAeGwvd29ya2Jvb2sueG1sjY9BDoJADEWvQnoACy5cTICVN/AEIxRnAp1O2iF6fFFk7+r/5v+85rdP0fkuMlcvXpJ1EErJDtGGQOztJJnSlkyi7Mt26gMtK/nRAlHhBc91fUH2McFOcPoPQ6YpDnSVYWVKZYcoLb5ESRZiNujb7wf7aZU8Uwe3j2+gUhfHDrQB7Fs8inhs6d9QSwMEFAAAAAgAAAAhXJG+OlFXAAAAqAAAABoAAAB4bC9fcmVscy93b3JrYm9vay54bWwucmVsc7MJSs1JLMnMzyvOyCwotrNB5ip4ptgqFQWXVOakFisphFQWpNoqVegXw/iJRempJbZKEL5eRW6Okj42/YYIreX5RdnFGampJQjdcKFifTBlCDNIH9VhAFBLAwQUAAAACAAAACFceiJjtpUAAAD0AAAADQAAAHhsL3N0eWxlcy54bWx9TzEOwjAM/IqVD5QwJ5FYIjEwwcAaBYdGJGnVOKjl9bQNRUws9p3PPp1FpinguUUkJVyXKIPtSiLJOKsDJZKJCE8TJDshDd5m0H6kMiBrlMivKnG+sKZerC0rYTGEq/ta7mfL0UEqUUc63iTbMVg2K2z+iWD6PkyH4O8p4hbPbBRyO/j0uHTar9KSZHRz+QSY0c+fb1BLAwQUAAAACAAAACFcQrXngLoAAAAmAQAAGAAAAHhsL3dvcmtzaGVldHMvc2hlZXQxLnhtbE2QUQ6DIAyGr0I4wKpu+rAgyZLdYA97JsommYCBTj3+Ci7GJoXSn/9LU7H48ImD1shWO7rY8gFxugLEbtBWxZOftCPl5YNVSM/whjgFrfpssiNURdGAVcZxKTo/xnwya1zLS86sWvO9mB6HljenmrPuG9Hb59YpOUgBmzEj7wqVFMEvLCSVcKm4ESNmErbcuNE4/cBAqiEfSvUPAUi01IOOkig7qtpRqZplWZ0vdSNgPv6Fwwiwr0b+AFBLAQIUAxQAAAAIAAAAIVxVm1sOiQAAANYAAAAPAAAAAAAAAAAAAACAAQAAAAB4bC93b3JrYm9vay54bWxQSwECFAMUAAAACAAAACFckb46UVcAAACoAAAAGgAAAAAAAAAAAAAAgAG2AAAAeGwvX3JlbHMvd29ya2Jvb2sueG1sLnJlbHNQSwECFAMUAAAACAAAACFceiJjtpUAAAD0AAAADQAAAAAAAAAAAAAAgAFFAQAAeGwvc3R5bGVzLnhtbFBLAQIUAxQAAAAIAAAAIVxCteeAugAAACYBAAAYAAAAAAAAAAAAAACAAQUCAAB4bC93b3Jrc2hlZXRzL3NoZWV0MS54bWxQSwUGAAAAAAQABAAGAQAA9QIAAAAA"

///|
// The same synthetic face with a zero-width number sign.
let fit_zero_hash_font = "AAEAAAAKAIAAAwAgT1MvMlzOVTIAAACsAAAAYGNtYXAADACxAAABDAAAACxnbHlmAAAAAAAAATgAAAAQaGVhZGL8Qz0AAAFIAAAANmhoZWEHCgOBAAABgAAAACRobXR421YAAAAAAaQAAAGAbG9jYQAAAAAAAAMkAAAAwm1heHAAYQAAAAAD6AAAACBuYW1lDYMeXwAABAgAAAC8cG9zdP+fADIAAATEAAAAIAAEAfQBkAAFAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAMAAAAAAAAAAAAAAABNRlRSAEAAIAB+AyD/OAAAAyAAyAAAAAAAAAAAArwCvAAgACAAAQAAAAEAAwABAAAADAAEACAAAAAEAAQAAQAAAH7//wAAACD////hAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAAQAARiUbX18PPPUAAAPoAAAAAAAAAAAAAAAAAAAAAAAA/zgD6AMgAAAACAACAAAAAAAAAAEAAAMg/zgAAAPoAAAAAAPoAAEAAAAAAAAAAAAAAAAAAABgAfQAAAD6AAACWAAAAlgAAAAAAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAAB9AAAAfQAAAH0AAAB9AAAAfQAAAH0AAAB9AAAAfQAAAH0AAAB9AAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAA2AAMAAQQJAAEAHgAAAAMAAQQJAAIADgAeAAMAAQQJAAQALgAsAAMAAQQJAAYALABaAE0AZQB0AHIAaQBjAHMAIABGAGkAeAB0AHUAcgBlAFIAZQBnAHUAbABhAHIATQBlAHQAcgBpAGMAcwAgAEYAaQB4AHQAdQByAGUAIABSAGUAZwB1AGwAYQByAE0AZQB0AHIAaQBjAHMARgBpAHgAdAB1AHIAZQAtAFIAZQBnAHUAbABhAHIAAwAAAAAAAP+cADIAAAAAAAAAAAAAAAAAAAAAAAAAAA=="

///|
test "XLSX shrink and General fitting use supplied font advances" {
  let face = Some(fixture_face(metrics_fixture_font))
  let measured = xlsx_plain_shrink_scale("aaaaaaaa", 31.0, 11.0, face)
  let estimated = xlsx_plain_shrink_scale("aaaaaaaa", 31.0, 11.0, None)
  assert_true((measured - 31.0 / 52.8).abs() < 0.000001)
  assert_true((estimated - 31.0 / 48.4).abs() < 0.000001)
  assert_eq(xlsx_fit_plain_number(123456.0, 34.0, 11.0, face), "123456")
  assert_true(xlsx_fit_plain_number(123456.0, 34.0, 11.0, None) != "123456")
  let zero_hash = Some(fixture_face(fit_zero_hash_font))
  assert_eq(xlsx_fitted_advance('#', false, 11.0, zero_hash), 0.0)
  assert_eq(
    xlsx_hash_advance(11.0, zero_hash),
    @sheet.sized_fallback_advance('#', false, 11.0),
  )
  let missing = Some(fixture_face(metrics_fixture_nodigits_font))
  assert_eq(
    xlsx_fit_plain_number(123456.0, 34.0, 11.0, missing),
    xlsx_fit_plain_number(123456.0, 34.0, 11.0, None),
  )
  let result = convert_plain_with_font(
    fixture_workbook(fit_metrics_workbook),
    fixture_workbook(metrics_fixture_font),
  )
  assert_true(text_positions(result.bdf).contains("123456"))
  let without = convert_plain_no_fonts(fixture_workbook(fit_metrics_workbook))
  assert_false(text_positions(without.bdf).contains("123456"))
  let width = sheet_first_view_columns(result.bdf)[0].size
  let expected = 11.0 * (width - 3.75) / 52.8
  let doc = @core.open_single(result.bdf)
  let mut size = 0.0
  let mut found = false
  for part in doc.manifest.parts {
    if part.kind != "obj" {
      continue
    }
    let resources = @core.decode_object_resources(doc.part(part.hash))
    let mut current_size = 0.0
    for command in @render.compile_object(resources.object) {
      match command {
        Font(_, font_size) => current_size = font_size
        FillText(text, _, _, _) if text == "aaaaaaaa" => {
          size = current_size
          found = true
        }
        _ => ()
      }
    }
  }
  assert_true(found)
  assert_true((size - expected).abs() < 0.001)
}
