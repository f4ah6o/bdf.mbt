///|
fn shape_tag_workbook(drawing : String) -> Bytes raise {
  let content_types =
    #|<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/other/custom.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/></Types>
  let rels =
    #|<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>
  let workbook =
    #|<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="帳票" sheetId="1" r:id="rId1"/></sheets></workbook>
  let workbook_rels =
    #|<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>
  let sheet =
    #|<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>{{cell}}</t></is></c></row></sheetData><drawing r:id="rId7"/></worksheet>
  let sheet_rels =
    #|<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId7" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../other/custom.xml"/><Relationship Id="rId8" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../other/orphan.xml"/></Relationships>
  @ooxml.stored_zip([
    ("[Content_Types].xml", @utf8.encode(content_types)),
    ("_rels/.rels", @utf8.encode(rels)),
    ("xl/workbook.xml", @utf8.encode(workbook)),
    ("xl/_rels/workbook.xml.rels", @utf8.encode(workbook_rels)),
    ("xl/worksheets/sheet1.xml", @utf8.encode(sheet)),
    ("xl/worksheets/_rels/sheet1.xml.rels", @utf8.encode(sheet_rels)),
    ("xl/other/custom.xml", @utf8.encode(drawing)),
    ("xl/other/orphan.xml", @utf8.encode(drawing)),
  ])
}

///|
fn shape_tag_drawing(first : String, second : String) -> String {
  (
    #|<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
    #|<xdr:oneCellAnchor><xdr:from><xdr:col>1</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>2</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from><xdr:ext cx="3600000" cy="540000"/>
    #|<xdr:sp><xdr:nvSpPr><xdr:cNvPr id="1" name="宛名"/><xdr:cNvSpPr txBox="1"/></xdr:nvSpPr><xdr:spPr><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></xdr:spPr><xdr:txBody><a:bodyPr/><a:lstStyle/>FIRST</xdr:txBody></xdr:sp><xdr:clientData/></xdr:oneCellAnchor>
    #|<xdr:oneCellAnchor><xdr:from><xdr:col>1</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>5</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from><xdr:ext cx="3600000" cy="540000"/>
    #|<xdr:sp><xdr:nvSpPr><xdr:cNvPr id="2" name="明細"/><xdr:cNvSpPr/></xdr:nvSpPr><xdr:spPr><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></xdr:spPr><xdr:txBody><a:bodyPr/><a:lstStyle/>SECOND</xdr:txBody></xdr:sp><xdr:clientData/></xdr:oneCellAnchor>
    #|</xdr:wsDr>
  )
  .replace(old="FIRST", new=first)
  .replace(old="SECOND", new=second)
}

///|
test "xlsx shape tags inspect and fill in XLSX and BDF" {
  let first =
    #|<a:p><a:r><a:rPr b="1"/><a:t>前😀 {</a:t></a:r><a:r><a:t>{name</a:t></a:r><a:r><a:rPr i="1"/><a:t>}} 後</a:t></a:r></a:p>
  let second =
    #|<a:p><a:r><a:t>{{#show}}可{{! comment: 'a}}{{/show}}{{^hide}}視{{/hide}}{{#hide}}不可{{/hide}}{{^show}}不可{{/show}}{{#items}}{{label}};{{/items}}</a:t></a:r></a:p>
  let drawing = shape_tag_drawing(first, second)
  let workbook = shape_tag_workbook(drawing)
  let json =
    #|{"cell":"Cell","name":"東京&大阪","show":true,"hide":false,"items":[{"label":"甲"},{"label":"乙"}]}
  let data = @utf8.encode(json)
  let fields = inspect(workbook)
  assert_eq(fields[0].name, "cell")
  assert_eq(fields[0].at, ["帳票!A1"])
  assert_eq(fields[1].name, "name")
  assert_eq(fields[1].at, ["帳票!宛名"])
  assert_true(
    fields.any(fn(f) {
      f.name == "label" &&
      f.at == ["帳票!明細"] &&
      f.in_sections == ["items"]
    }),
  )
  let filled = fill_bytes(workbook, data, strict=true)
  assert_eq(inspect(filled).length(), 0)
  let reopened = @source_xlsx.read_xlsx_workbook(filled)
  let raw = reopened.ooxml_package.read("xl/other/custom.xml")
  let xml = @utf8.decode_lossy(raw[:])
  assert_true(xml.contains("<a:rPr b=\"1\"/><a:t>前😀 </a:t>"))
  assert_true(xml.contains("<a:rPr b=\"1\"/><a:t>東京&amp;大阪</a:t>"))
  assert_true(xml.contains("<a:rPr i=\"1\"/><a:t> 後</a:t>"))
  assert_true(xml.contains("<xdr:row>5</xdr:row>"))
  assert_true(!xml.contains("不可") && !xml.contains("comment:"))
  assert_true(xml.contains("<a:t>甲</a:t>") && xml.contains("<a:t>乙</a:t>"))
  let orphan = reopened.ooxml_package.read("xl/other/orphan.xml")
  assert_eq(orphan, @utf8.encode(drawing))
  let result = fill(workbook, data, strict=true)
  let document = @core.open_single(result.bdf)
  let shape_text : Map[String, (Double, Double)] = Map([])
  for view in document.manifest.views {
    let tiles = match view.tiles_ref {
      Some(hash) => @core.decode_tile_index(document.part(hash))
      None => view.tiles
    }
    for tile in tiles {
      let object = @core.decode_object(document.part(tile.object))
      for command in @render.compile_object(object) {
        if command is UseAt(hash, x, y) {
          let child = @core.decode_object(document.part(hash))
          let text = StringBuilder()
          for draw in @render.compile_object(child) {
            if draw is FillText(value, _, _, _) {
              text.write_string(value)
            }
          }
          shape_text[text.to_string()] = (x, y)
        }
      }
    }
  }
  let address = shape_text
    .iter()
    .find_first(fn(entry) { entry.0.contains("東京&大阪") })
  let detail = shape_text.get("可視甲;乙;")
  assert_true(
    address is Some((_, (x1, y1))) &&
    detail is Some((x2, y2)) &&
    x1 == x2 &&
    y2 > y1 &&
    x1 > 0.0 &&
    y1 > 0.0,
  )
}

///|
test "xlsx drawing errors identify the shape" {
  let cross =
    #|<a:p><a:r><a:t>{{#show}}前</a:t></a:r></a:p><a:p><a:r><a:t>後{{/show}}</a:t></a:r></a:p>
  let missing = "<a:p><a:r><a:t>{{missing}}</a:t></a:r></a:p>"
  let workbook = shape_tag_workbook(shape_tag_drawing(cross, "<a:p/>"))
  let values = b"{\"cell\":\"Cell\",\"show\":true}"
  try inspect(workbook) catch {
    XlsxFormError(message) =>
      assert_true(
        message.contains("帳票!宛名") && message.contains("not closed"),
        msg=message,
      )
  } noraise {
    _ => fail("inspect accepted a cross-paragraph section")
  }
  try fill_bytes(workbook, values) catch {
    XlsxFormError(message) =>
      assert_true(
        message.contains("帳票!宛名") && message.contains("not closed"),
        msg=message,
      )
    error => raise error
  } noraise {
    _ => fail("fill accepted a cross-paragraph section")
  }
  let workbook = shape_tag_workbook(shape_tag_drawing(missing, "<a:p/>"))
  try fill_bytes(workbook, values, strict=true) catch {
    XlsxFormError(message) =>
      assert_true(
        message.contains("帳票!宛名") && message.contains("missing"),
        msg=message,
      )
    error => raise error
  } noraise {
    _ => fail("strict fill accepted an undefined shape value")
  }
  let result = fill(workbook, values)
  assert_true(
    result.warnings.any(fn(w) {
      w.contains("帳票!宛名") && w.contains("missing")
    }),
  )
}
