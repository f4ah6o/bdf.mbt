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

///|
test "XLSX stacked shrinkToFit (rotation 255) fits single-char width and stacked height" {
  // 8 full-width characters stacked in an 18pt-wide, 140pt-tall cell at 9pt should NOT shrink.
  let fits = xlsx_stacked_shrink_scale("①あいうえおかき", 14.25, 140.0, 9.0, None)
  assert_eq(fits, 1.0)
  // Stacked height exceeding available cell height shrinks proportionally.
  let tight_h = xlsx_stacked_shrink_scale("①あいうえおかき", 14.25, 45.0, 9.0, None)
  assert_true(tight_h > 0.3 && tight_h < 0.7)
}

///|
// Two shrink-to-fit runs with different sizes and a raised second baseline.
let fit_rich_metrics_workbook = "UEsDBBQAAAAIAAAAIVxVm1sOiQAAANYAAAAPAAAAeGwvd29ya2Jvb2sueG1sjY9BDoJADEWvQnoACy5cTICVN/AEIxRnAp1O2iF6fFFk7+r/5v+85rdP0fkuMlcvXpJ1EErJDtGGQOztJJnSlkyi7Mt26gMtK/nRAlHhBc91fUH2McFOcPoPQ6YpDnSVYWVKZYcoLb5ESRZiNujb7wf7aZU8Uwe3j2+gUhfHDrQB7Fs8inhs6d9QSwMEFAAAAAgAAAAhXJG+OlFXAAAAqAAAABoAAAB4bC9fcmVscy93b3JrYm9vay54bWwucmVsc7MJSs1JLMnMzyvOyCwotrNB5ip4ptgqFQWXVOakFisphFQWpNoqVegXw/iJRempJbZKEL5eRW6Okj42/YYIreX5RdnFGampJQjdcKFifTBlCDNIH9VhAFBLAwQUAAAACAAAACFceiJjtpUAAAD0AAAADQAAAHhsL3N0eWxlcy54bWx9TzEOwjAM/IqVD5QwJ5FYIjEwwcAaBYdGJGnVOKjl9bQNRUws9p3PPp1FpinguUUkJVyXKIPtSiLJOKsDJZKJCE8TJDshDd5m0H6kMiBrlMivKnG+sKZerC0rYTGEq/ta7mfL0UEqUUc63iTbMVg2K2z+iWD6PkyH4O8p4hbPbBRyO/j0uHTar9KSZHRz+QSY0c+fb1BLAwQUAAAACAAAACFc0ag3ZwQBAADLAQAAGAAAAHhsL3dvcmtzaGVldHMvc2hlZXQxLnhtbG2RzWrDMAyAX8X4AaY03coYSaCk9DzYYWcn9RrT2A6ykpQ9/aR0hMAmjK3fT5ZdzBFvqbOW1N33IZW6IxreAFLbWW/SUxxs4MhXRG+ITbxCGtCay1Lke8iz7ADeuKCroo19WnblXSj1Titv7ss5uwt1rO21asdE0X/+OjRUBTzqFuLJkKkKjLNCiTJNlCMj0gKiUrvQu2A/CDnquA55vfOWvtVkes56FSgzIyq8NqU+n+s6YxH3KP2WdKqMSAEknn8w+R+MQOpa3JNFOvbuGh65aRwsphbdQBJNhO5mWWk23RqRtRvIzaEVI87rwPk6sGhTtcv3zy+HAqZtLmweCtb/q34AUEsBAhQDFAAAAAgAAAAhXFWbWw6JAAAA1gAAAA8AAAAAAAAAAAAAAIABAAAAAHhsL3dvcmtib29rLnhtbFBLAQIUAxQAAAAIAAAAIVyRvjpRVwAAAKgAAAAaAAAAAAAAAAAAAACAAbYAAAB4bC9fcmVscy93b3JrYm9vay54bWwucmVsc1BLAQIUAxQAAAAIAAAAIVx6ImO2lQAAAPQAAAANAAAAAAAAAAAAAACAAUUBAAB4bC9zdHlsZXMueG1sUEsBAhQDFAAAAAgAAAAhXNGoN2cEAQAAywEAABgAAAAAAAAAAAAAAIABBQIAAHhsL3dvcmtzaGVldHMvc2hlZXQxLnhtbFBLBQYAAAAABAAEAAYBAAA/AwAAAAA="

///|
test "XLSX rich shrink uses the supplied advance for size, spacing, and row height" {
  let workbook = fixture_workbook(fit_rich_metrics_workbook)
  let font = fixture_workbook(metrics_fixture_font)
  let result = convert_plain_with_font(workbook, font)
  for views in ["print", "both"] {
    let printed = @core.open_single(
      convert_plain_with_font(workbook, font, views~).bdf,
    )
    let view = printed.manifest.views.filter(view => view.id == "print1")[0]
    let index = @core.decode_text_index(printed.part(view.text_index.unwrap()))
    assert_eq(@core.TextSearch::new(index).search("aaaaabbbbb").length(), 1)
  }
  let width = sheet_first_view_columns(result.bdf)[0].size
  let scale = (width - 3.75) / (5.0 * 0.6 * (18.0 + 8.0))
  assert_true(scale < 1.0)
  let doc = @core.open_single(result.bdf)
  let runs : Array[(Double, Double, Double, Double)] = []
  let decorations : Array[(Double, Double, Double)] = []
  for part in doc.manifest.parts {
    if part.kind != "obj" {
      continue
    }
    let resources = @core.decode_object_resources(doc.part(part.hash))
    let mut size = 0.0
    for command in @render.compile_object(resources.object) {
      match command {
        Font(_, font_size) => size = font_size
        FillText(text, x, y, advance) if text == "aaaaa" || text == "bbbbb" =>
          runs.push((x, y, advance, size))
        FillRect(x, y, width, _) => decorations.push((x, y, width))
        _ => ()
      }
    }
  }
  assert_eq(runs.length(), 2)
  let (x1, y1, advance1, size1) = runs[0]
  let (x2, y2, advance2, size2) = runs[1]
  assert_true((size1 - 18.0 * scale).abs() < 0.001)
  assert_true((size2 - 8.0 * scale).abs() < 0.001)
  assert_true((advance1 - 5.0 * 0.6 * size1).abs() < 0.001)
  assert_true((advance2 - 5.0 * 0.6 * size2).abs() < 0.001)
  assert_true((x2 - x1 - advance1).abs() < 0.001)
  assert_true((y1 - y2 - 12.0 * scale * 0.33).abs() < 0.001)
  for (run_x, decoration_y, advance) in [
    (x1, y1 + size1 * 0.1, advance1),
    (x2, y2 - size2 * 0.3, advance2),
  ] {
    assert_true(decorations.any(rect => {
      let (x, y, width) = rect
      (x - run_x).abs() < 0.001 &&
      (y - decoration_y).abs() < 0.001 &&
      (width - advance).abs() < 0.001
    }))
  }
  let face = Some(fixture_face(metrics_fixture_font))
  let line_height = xlsx_fitted_line_height(18.0 * scale, face)
  let expected_height = ((line_height / 0.75 - 0.05).ceil() + 2.0) * 0.75
  assert_eq(sheet_row_size(sheet_first_view_rows(result.bdf), 0), expected_height)
}

///|
// A tall rotated cell whose text fits at its declared size.
let fit_rotated_rich_metrics_workbook = "UEsDBBQAAAAIAAAAIVxVm1sOiQAAANYAAAAPAAAAeGwvd29ya2Jvb2sueG1sjY9BDoJADEWvQnoACy5cTICVN/AEIxRnAp1O2iF6fFFk7+r/5v+85rdP0fkuMlcvXpJ1EErJDtGGQOztJJnSlkyi7Mt26gMtK/nRAlHhBc91fUH2McFOcPoPQ6YpDnSVYWVKZYcoLb5ESRZiNujb7wf7aZU8Uwe3j2+gUhfHDrQB7Fs8inhs6d9QSwMEFAAAAAgAAAAhXJG+OlFXAAAAqAAAABoAAAB4bC9fcmVscy93b3JrYm9vay54bWwucmVsc7MJSs1JLMnMzyvOyCwotrNB5ip4ptgqFQWXVOakFisphFQWpNoqVegXw/iJRempJbZKEL5eRW6Okj42/YYIreX5RdnFGampJQjdcKFifTBlCDNIH9VhAFBLAwQUAAAACAAAACFcsMQHUqEAAAAGAQAADQAAAHhsL3N0eWxlcy54bWx9T7sOwjAM/BUrPxDKhpREYqnEwAIMrFFxaEQeVeOilK+nbShiYrHvfPbpLBKNDs8tIilhYqAETRwCSVaxMlAiaI/w1E6yI1JvmwS1zTT0yLgS6VWkqpoZLxdLS0o06NzVfC23k2U2EAZfezrcJNswmDcL5P9E0F3nxr2z9+BxjadXCqntbXhcYm0XCQgznSJpsjFItlvMeTZT+USa0M/nb1BLAwQUAAAACAAAACFcI+SxsegAAACUAQAAGAAAAHhsL3dvcmtzaGVldHMvc2hlZXQxLnhtbHWRwWrEIBCGX0V8gE6SdrdQjFBSlh4LPfQ8ydpENmoYp5t9/KpLQy4VUX/n/2ZGVGugS5yMYXFzs4+tnJiXF4A4TMZhfAiL8SnyHcghJ0kjxIUMngvkZmiq6ggOrZdaDWGOZRXO+lbWUji8lX21Z55a+SzF8BM5uK+7riVoBXesJHxDRq0orIIKN3GCDn/Uu7Fjvqlzrex4TZZYjOnW+tl688mUojYlpDQ/qPQTSNDYt/J06roqjVK2BFkjogLO+h8kA123R/q+3xDIpWDIIqxb683WYT5ddd08Ph2OCq57L+yeDNtH6F9QSwECFAMUAAAACAAAACFcVZtbDokAAADWAAAADwAAAAAAAAAAAAAAgAEAAAAAeGwvd29ya2Jvb2sueG1sUEsBAhQDFAAAAAgAAAAhXJG+OlFXAAAAqAAAABoAAAAAAAAAAAAAAIABtgAAAHhsL19yZWxzL3dvcmtib29rLnhtbC5yZWxzUEsBAhQDFAAAAAgAAAAhXLDEB1KhAAAABgEAAA0AAAAAAAAAAAAAAIABRQEAAHhsL3N0eWxlcy54bWxQSwECFAMUAAAACAAAACFcI+SxsegAAACUAQAAGAAAAAAAAAAAAAAAgAERAgAAeGwvd29ya3NoZWV0cy9zaGVldDEueG1sUEsFBgAAAAAEAAQABgEAAC8DAAAAAA=="

///|
test "XLSX measured rich shrink preserves the legacy fit for rotated runs" {
  let result = convert_plain_with_font(
    fixture_workbook(fit_rotated_rich_metrics_workbook),
    fixture_workbook(metrics_fixture_font),
  )
  let doc = @core.open_single(result.bdf)
  let mut found = 0
  for part in doc.manifest.parts {
    if part.kind != "obj" {
      continue
    }
    let resources = @core.decode_object_resources(doc.part(part.hash))
    let mut size = 0.0
    for command in @render.compile_object(resources.object) {
      match command {
        Font(_, font_size) => size = font_size
        FillText(text, _, _, advance) if text == "aaa" || text == "bbb" => {
          found += 1
          assert_eq(size, 11.0)
          assert_true((advance - 19.8).abs() < 0.001)
        }
        _ => ()
      }
    }
  }
  assert_eq(found, 2)
}

///|
// The same mixed runs, right aligned with room to render at their authored sizes.
let unshrunk_rich_metrics_workbook = "UEsDBBQAAAAIAAAAIVxVm1sOiQAAANYAAAAPAAAAeGwvd29ya2Jvb2sueG1sjY9BDoJADEWvQnoACy5cTICVN/AEIxRnAp1O2iF6fFFk7+r/5v+85rdP0fkuMlcvXpJ1EErJDtGGQOztJJnSlkyi7Mt26gMtK/nRAlHhBc91fUH2McFOcPoPQ6YpDnSVYWVKZYcoLb5ESRZiNujb7wf7aZU8Uwe3j2+gUhfHDrQB7Fs8inhs6d9QSwMEFAAAAAgAAAAhXJG+OlFXAAAAqAAAABoAAAB4bC9fcmVscy93b3JrYm9vay54bWwucmVsc7MJSs1JLMnMzyvOyCwotrNB5ip4ptgqFQWXVOakFisphFQWpNoqVegXw/iJRempJbZKEL5eRW6Okj42/YYIreX5RdnFGampJQjdcKFifTBlCDNIH9VhAFBLAwQUAAAACAAAACFc5rgx0pcAAAD3AAAADQAAAHhsL3N0eWxlcy54bWx9TzEOwyAM/IrFB9J0BqQukTp06tIVpSYgAYnAqZK8vhCaqlMX2+c7n8480erwbhBJcj0GStCPcyDBWlYXkgflEV7KCXZDirZP0NmF5oiskTxtlWrbgpp6sbckeY/OPfTX8pwtFw1h9p2n61OwE4OirGPzjwQ1TW69ODsEj0c8dUAwY7RbFpck0Q6G9jCLzuWTIU8/r74BUEsDBBQAAAAIAAAAIVwImgsGBAEAAMsBAAAYAAAAeGwvd29ya3NoZWV0cy9zaGVldDEueG1sbZHNaoQwEIBfJeQBOuq2SykaWCx7LvTQc3RTDWsSmYy69OmbURChHUIyv99kknIJeI+9MSQebvCxkj3R+AYQ2944HZ/CaHyKfAd0mpKJHcQRjb6tRW6AIsvO4LT1UpVtGOK6C2d9JXMpnH6s52Jv1FeyKKRop0jBfW2OXIIqYatbie+atCoxLAI5mmisXBIiriCqpPWD9eaTMEVtqsO0PtIWf8Ssh5T1ytDEDCiwayp5vdZ1loTdE/db00lplhKIPf9gij8YhtQ1u2eDdBls57fcOI0GY4t2JI5GQns3SWkO3RqWvRvwzaFlIyz7wMU+MGuzyovT88u5hPmYC4eHgv3/1C9QSwECFAMUAAAACAAAACFcVZtbDokAAADWAAAADwAAAAAAAAAAAAAAgAEAAAAAeGwvd29ya2Jvb2sueG1sUEsBAhQDFAAAAAgAAAAhXJG+OlFXAAAAqAAAABoAAAAAAAAAAAAAAIABtgAAAHhsL19yZWxzL3dvcmtib29rLnhtbC5yZWxzUEsBAhQDFAAAAAgAAAAhXOa4MdKXAAAA9wAAAA0AAAAAAAAAAAAAAIABRQEAAHhsL3N0eWxlcy54bWxQSwECFAMUAAAACAAAACFcCJoLBgQBAADLAQAAGAAAAAAAAAAAAAAAgAEHAgAAeGwvd29ya3NoZWV0cy9zaGVldDEueG1sUEsFBgAAAAAEAAQABgEAAEEDAAAAAA=="

///|
test "XLSX unshrunk mixed rich runs use supplied advances for right alignment and decoration" {
  let workbook = fixture_workbook(unshrunk_rich_metrics_workbook)
  let font = fixture_workbook(metrics_fixture_font)
  let result = convert_plain_with_font(workbook, font)
  for views in ["print", "both"] {
    let printed = @core.open_single(
      convert_plain_with_font(workbook, font, views~).bdf,
    )
    let view = printed.manifest.views.filter(view => view.id == "print1")[0]
    let index = @core.decode_text_index(printed.part(view.text_index.unwrap()))
    assert_eq(@core.TextSearch::new(index).search("aaaaabbbbb").length(), 1)
  }
  let width = sheet_first_view_columns(result.bdf)[0].size
  let doc = @core.open_single(result.bdf)
  let runs : Array[(Double, Double, Double)] = []
  let decorations : Array[(Double, Double)] = []
  for part in doc.manifest.parts {
    if part.kind != "obj" {
      continue
    }
    let resources = @core.decode_object_resources(doc.part(part.hash))
    let mut size = 0.0
    for command in @render.compile_object(resources.object) {
      match command {
        Font(_, font_size) => size = font_size
        FillText(text, x, _, advance) if text == "aaaaa" || text == "bbbbb" =>
          runs.push((x, advance, size))
        FillRect(x, _, advance, _) => decorations.push((x, advance))
        _ => ()
      }
    }
  }
  assert_eq(runs.length(), 2)
  let (x1, advance1, size1) = runs[0]
  let (x2, advance2, size2) = runs[1]
  assert_eq(size1, 18.0)
  assert_eq(size2, 8.0)
  assert_true((advance1 - 54.0).abs() < 0.001)
  assert_true((advance2 - 24.0).abs() < 0.001)
  assert_true((x2 - x1 - advance1).abs() < 0.001)
  assert_true((x2 + advance2 - (width - 2.25)).abs() < 0.001)
  for (x, advance, _) in runs {
    assert_true(decorations.any(rect => {
      let (left, rect_width) = rect
      (left - x).abs() < 0.001 && (rect_width - advance).abs() < 0.001
    }))
  }
}

///|
// Wide W, narrow i, and measured line metrics in the synthetic face.
let measured_rich_wrap_font = "AAEAAAAKAIAAAwAgT1MvMlzOVTIAAACsAAAAYGNtYXAADACxAAABDAAAACxnbHlmAAAAAAAAATgAAAAQaGVhZGL8Qz0AAAFIAAAANmhoZWEHCgOBAAABgAAAACRobXR421YAAAAAAaQAAAGAbG9jYQAAAAAAAAMkAAAAwm1heHAAYQAAAAAD6AAAACBuYW1lDYMeXwAABAgAAAC8cG9zdP+fADIAAATEAAAAIAAEAfQBkAAFAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAMAAAAAAAAAAAAAAABNRlRSAEAAIAB+AyD/OAAAAyAAyAAAAAAAAAAAArwCvAAgACAAAQAAAAEAAwABAAAADAAEACAAAAAEAAQAAQAAAH7//wAAACD////hAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAAQAARiUbX18PPPUAAAPoAAAAAAAAAAAAAAAAAAAAAAAA/zgD6AMgAAAACAACAAAAAAAAAAEAAAOg/xQAAAPoAAAAAAPoAAEAAAAAAAAAAAAAAAAAAABgAfQAAAD6AAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAAB9AAAAfQAAAH0AAAB9AAAAfQAAAH0AAAB9AAAAfQAAAH0AAAB9AAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAADtgAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAAA+gAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAlgAAAJYAAACWAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAA2AAMAAQQJAAEAHgAAAAMAAQQJAAIADgAeAAMAAQQJAAQALgAsAAMAAQQJAAYALABaAE0AZQB0AHIAaQBjAHMAIABGAGkAeAB0AHUAcgBlAFIAZQBnAHUAbABhAHIATQBlAHQAcgBpAGMAcwAgAEYAaQB4AHQAdQByAGUAIABSAGUAZwB1AGwAYQByAE0AZQB0AHIAaQBjAHMARgBpAHgAdAB1AHIAZQAtAFIAZQBnAHUAbABhAHIAAwAAAAAAAP+cADIAAAAAAAAAAAAAAAAAAAAAAAAAAA=="

///|
// Growing wrap, shrinking wrap, a taller peer, and fixed rows of 30 and 70 pt.
let measured_rich_wrap_workbook = "UEsDBBQAAAAIAAAAIVxVm1sOiQAAANYAAAAPAAAAeGwvd29ya2Jvb2sueG1sjY9BDoJADEWvQnoACy5cTICVN/AEIxRnAp1O2iF6fFFk7+r/5v+85rdP0fkuMlcvXpJ1EErJDtGGQOztJJnSlkyi7Mt26gMtK/nRAlHhBc91fUH2McFOcPoPQ6YpDnSVYWVKZYcoLb5ESRZiNujb7wf7aZU8Uwe3j2+gUhfHDrQB7Fs8inhs6d9QSwMEFAAAAAgAAAAhXJG+OlFXAAAAqAAAABoAAAB4bC9fcmVscy93b3JrYm9vay54bWwucmVsc7MJSs1JLMnMzyvOyCwotrNB5ip4ptgqFQWXVOakFisphFQWpNoqVegXw/iJRempJbZKEL5eRW6Okj42/YYIreX5RdnFGampJQjdcKFifTBlCDNIH9VhAFBLAwQUAAAACAAAACFcDNn9AaEAAAApAQAADQAAAHhsL3N0eWxlcy54bWx9UDEOwjAM/IqVD5QAA0MaiaUSAxMMrFFxoFKSVo0LKa8naSjqAot99tnnk4Wn0eDpjkhS6NaRh7odHJVszXJDCqcswkOZkh2R+qb2UDWBhh5ZIYV/ZYrzVBV5I8eZ2u4W1JS8FDUac9Hfa5t4LWhwg60sHa4lWzFIkxkW/0hQXWfGvWluzmLS4lFLzSU8e9WdMUz9ZCPo32J54mMtosVz3lBLAwQUAAAACAAAACFcYp77Ug0BAAAYBAAAGAAAAHhsL3dvcmtzaGVldHMvc2hlZXQxLnhtbM2Uz0rEMBDGXyXkAZza7qpIG1D24FHwsOfQjduw+VOSWbv49E7SWgXLIl7cUNJkZr4vv8C09eDDIXZKITtZ42LDO8T+HiC2nbIyXvleOcq8+mAl0jbsIfZByV0WWQNlUdyAldpxUbfexDwzq13Drzmz8pTfg95hR6uKs/YY0dvtFOAgahh12XEjUYo6+IGFlCW3tHggi5iNsOHaGe3UCwbKatIFep5piu/sTRqqusumOYZiO40aMAUXysuz5ZCOgDZt/DCTlTNZ+WcyPY1fkv0oXyarZrLq/8kyyOMIUi6CoOiVCqNy8T4rzjrSVcVn5zwpvU+Rr+ZYXVhzrEfk2zPI60tBhm9fHcw/A/EBUEsBAhQDFAAAAAgAAAAhXFWbWw6JAAAA1gAAAA8AAAAAAAAAAAAAAIABAAAAAHhsL3dvcmtib29rLnhtbFBLAQIUAxQAAAAIAAAAIVyRvjpRVwAAAKgAAAAaAAAAAAAAAAAAAACAAbYAAAB4bC9fcmVscy93b3JrYm9vay54bWwucmVsc1BLAQIUAxQAAAAIAAAAIVwM2f0BoQAAACkBAAANAAAAAAAAAAAAAACAAUUBAAB4bC9zdHlsZXMueG1sUEsBAhQDFAAAAAgAAAAhXGKe+1INAQAAGAQAABgAAAAAAAAAAAAAAIABEQIAAHhsL3dvcmtzaGVldHMvc2hlZXQxLnhtbFBLBQYAAAAABAAEAAYBAABUAwAAAAA="

///|
test "XLSX measured rich wrapping commits drawing and row heights together" {
  let workbook = fixture_workbook(measured_rich_wrap_workbook)
  let font = fixture_workbook(measured_rich_wrap_font)
  let result = convert_plain_with_font(workbook, font)
  let rows = sheet_first_view_rows(result.bdf)
  assert_eq(sheet_row_size(rows, 0), 61.5)
  assert_eq(sheet_row_size(rows, 1), 43.5)
  assert_eq(sheet_row_size(rows, 2), 49.5)
  assert_eq(sheet_row_size(rows, 3), 30.0)
  assert_eq(sheet_row_size(rows, 4), 70.0)
  let doc = @core.open_single(result.bdf)
  let runs : Map[String, Array[String]] = Map([])
  for part in doc.manifest.parts {
    if part.kind != "obj" {
      continue
    }
    let resources = @core.decode_object_resources(doc.part(part.hash))
    let mut reference = ""
    for command in @render.compile_object(resources.object) {
      match command {
        Mark(2, cell) => reference = cell
        FillText(text, _, _, _) =>
          match runs.get(reference) {
            Some(texts) => texts.push(text)
            None => runs[reference] = [text]
          }
        _ => ()
      }
    }
  }
  assert_eq(runs["A1"], ["WWWW", "WWWW", "WWWWWW", "WW"])
  assert_eq(runs["A2"], ["iiiiiii", "i", "iiiiiiii"])
  assert_eq(runs["A3"], ["iiiiiiii", "iiiiiiii"])
  assert_eq(runs["B3"], ["peer"])
  assert_eq(runs["A4"], ["WWWWWWW", "W", "WWWWWWWW"])
  assert_eq(runs["A5"], ["WWWW", "WWWW", "WWWWWW", "WW"])
}

///|
test "XLSX search joins measured forced wraps in sheet and print views" {
  let workbook = fixture_workbook(measured_rich_wrap_workbook)
  let font = fixture_workbook(measured_rich_wrap_font)
  for views in ["sheet", "print", "both"] {
    let doc = @core.open_single(
      convert_plain_with_font(workbook, font, views~).bdf,
    )
    for view in doc.manifest.views {
      let index = @core.decode_text_index(doc.part(view.text_index.unwrap()))
      let search = @core.TextSearch::new(index)
      assert_eq(search.search("WWWWWWWWWWWWWWWW").length(), 2)
      assert_eq(search.search("iiiiiiiipeer").length(), 0)
    }
  }
}
