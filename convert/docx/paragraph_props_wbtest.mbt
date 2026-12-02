///|
fn check_docx_ppr(
  layers : Array[String],
  expected : DocxParagraphProps,
) -> Unit raise {
  let actual = docx_default_paragraph_props()
  for layer in layers {
    actual.apply_xml(layer)
  }
  assert_eq(actual, expected)
}

///|
test "DOCX paragraph props accept borders and shading" {
  let props = docx_default_paragraph_props()
  let border = try {
    props.apply_xml("<pPr><pBdr/></pPr>")
    true
  } catch {
    _ => false
  }
  assert_true(border)
  let shading = try {
    props.apply_xml("<pPr><shd fill=\"FFFF00\"/></pPr>")
    true
  } catch {
    _ => false
  }
  assert_true(shading)
}

///|
// Apply one w:pPr layer; repeatedly calling this implements style inheritance.
fn DocxParagraphProps::apply_xml(
  self : DocxParagraphProps,
  xml : String,
) -> Unit raise {
  if xml.contains("<!ENTITY") {
    raise InvalidDocx("OOXML part declares entities")
  }
  let reader = @xml.NamespaceReader::from_string(xml)
  let path : Array[String] = []
  let mut number_seen = false
  let mut level_seen = false
  let mut tabs_full = false
  while true {
    let event = reader.read_event()
    match event.kind {
      Start(element) | Empty(element) => {
        let name = element.name.local_name
        let depth = path.length()
        if depth == 1 {
          self.apply_element(element)
          if name == "numPr" {
            number_seen = false
            level_seen = false
          }
          if name == "tabs" {
            tabs_full = false
          }
        } else if depth == 2 && path[1] == "numPr" {
          if name == "numId" && !number_seen {
            number_seen = true
            self.number_id = docx_attribute(element, "val", "")
          } else if name == "ilvl" && !level_seen {
            level_seen = true
            self.level = docx_props_number(element, "val", 0.0).to_int()
          }
        } else if depth == 2 && path[1] == "tabs" && name == "tab" && !tabs_full {
          self.apply_tab(element)
          if self._tabs_truncated {
            tabs_full = true
          }
        }
        if event.kind is Start(_) {
          path.push(name)
        } else if depth == 1 && name == "tabs" {
          self.sort_tabs()
        }
      }
      End(_) => {
        if path.length() == 2 && path[1] == "tabs" {
          self.sort_tabs()
        }
        ignore(path.pop())
      }
      Eof => break
      _ => ()
    }
  }
}
