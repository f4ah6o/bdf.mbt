///|
fn check_pptx_manifest(
  name : String,
  chunks : Array[String],
  part : String,
  width : Double,
  height : Double,
  first_slide : Int64,
  slides : Array[(String, Bool)],
  contexts : Array[(String, String, Bool, Bool, Array[(String, String)])],
  shape_transforms : Array[
    Array[(String, (Double, Double, Double, Double, Double, Bool, Bool)?)],
  ],
  placeholders : Array[
    (
      Array[(String, String?)],
      Array[(String, String?)],
      Array[(String, String?)],
    ),
  ],
) -> Unit raise {
  let joined = StringBuilder()
  for chunk in chunks {
    joined.write_string(chunk)
  }
  let compressed = @base64.decode(joined.to_string()[:])
  let data = @gzip.decompress(compressed[:])
  let pptx_package = @ooxml.open_ooxml(data)
  let actual = pptx_presentation(pptx_package)
  assert_eq(actual._part, part, msg=name)
  assert_eq(actual.width, width, msg=name)
  assert_eq(actual.height, height, msg=name)
  assert_eq(actual._first_slide, first_slide, msg=name)
  assert_eq(actual.slides.length(), slides.length(), msg=name)
  for i in 0..<slides.length() {
    let (slide_part, hidden) = slides[i]
    let transforms = pptx_shape_transforms(pptx_package, slide_part).map(fn(shape) {
      let value = match shape.transform {
        Some(xf) =>
          Some(
            (xf.x, xf.y, xf.width, xf.height, xf.rotation, xf.flip_h, xf.flip_v),
          )
        None => None
      }
      (shape.kind, value)
    })
    assert_eq(transforms, shape_transforms[i])
    let (slide_ph, layout_ph, master_ph) = placeholders[i]
    let load_ph = fn(part : String) -> Array[(String, String?)] raise {
      if part == "" {
        return []
      }
      pptx_placeholders(pptx_package, part).map(fn(ph) { (ph.kind, ph.index) })
    }
    let slide_root = pptx_read_xml(pptx_package, slide_part)
    let context = pptx_slide_context(pptx_package, slide_part, slide_root)
    let (layout_part, master_part, draw_layout, draw_master, colors) = contexts[i]
    assert_eq(
      load_ph(slide_part),
      slide_ph,
      msg="\{name} slide placeholders \{i}",
    )
    assert_eq(
      load_ph(layout_part),
      layout_ph,
      msg="\{name} layout placeholders \{i}",
    )
    assert_eq(
      load_ph(master_part),
      master_ph,
      msg="\{name} master placeholders \{i}",
    )
    assert_eq(context._color_map.length(), colors.length())
    for (key, value) in colors {
      let mut found = false
      for (actual_key, actual_value) in context._color_map {
        if key == actual_key && value == actual_value {
          found = true
        }
      }
      assert_true(found)
    }
    assert_eq(
      (
        context.layout_part,
        context.master_part,
        context.draw_layout,
        context.draw_master,
      ),
      (layout_part, master_part, draw_layout, draw_master),
      msg="\{name} slide context \{i}",
    )
    assert_eq(
      actual.slides[i],
      { part: slide_part, hidden, },
      msg="\{name} slide \{i}",
    )
  }
}

///|
test "PPTX slide context honors visibility and color overrides from the parsed slide" {
  let pptx_package = @ooxml.open_ooxml(pptx_test_internal_deck())
  let slide_xml =
    #|<p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"
    #|       xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" showMasterSp="0">
    #|  <p:clrMapOvr><a:overrideClrMapping accent1="accent2"/></p:clrMapOvr>
    #|</p:sld>
  let slide_root = pptx_parse_xml(slide_xml)
  let context = pptx_slide_context(
    pptx_package, "ppt/slides/slide1.xml", slide_root,
  )
  assert_eq(context.layout_part, "ppt/slideLayouts/layout1.xml")
  assert_eq(context.master_part, "ppt/slideMasters/master1.xml")
  assert_false(context.draw_layout)
  assert_false(context.draw_master)
  assert_eq(context._color_map, [("accent1", "accent2")])
}

///|
test "PPTX sizes support standard and strict units" {
  assert_eq(pptx_measure("9144000", 0.0), 720.0)
  assert_eq(pptx_measure(" 10in ", 0.0), 720.0)
  assert_eq(pptx_measure("2.54cm", 0.0), 72.0)
  assert_eq(pptx_measure("garbage", 5.0), 5.0)
}

///|
fn pptx_matrix_bits(
  matrix : (Double, Double, Double, Double, Double, Double),
) -> Array[UInt32] {
  let (a, b, c, d, e, f) = matrix
  [
    Float::from_double(a).reinterpret_as_uint(),
    Float::from_double(b).reinterpret_as_uint(),
    Float::from_double(c).reinterpret_as_uint(),
    Float::from_double(d).reinterpret_as_uint(),
    Float::from_double(e).reinterpret_as_uint(),
    Float::from_double(f).reinterpret_as_uint(),
  ]
}

///|
// Read the direct shape placeholders in a slide, layout, or master.
fn pptx_placeholders(
  pptx_package : @ooxml.OoxmlPackage,
  part : String,
) -> Array[PptxPlaceholder] raise {
  let root = pptx_read_xml(pptx_package, part)
  let tree = pptx_child(pptx_child(Some(root), "cSld"), "spTree")
  let result : Array[PptxPlaceholder] = []
  for shape in pptx_children(tree) {
    for
      name in [
        "nvSpPr", "nvPicPr", "nvGraphicFramePr", "nvGrpSpPr", "nvCxnSpPr",
      ] {
      let ph = pptx_child(
        pptx_child(pptx_child(Some(shape), name), "nvPr"),
        "ph",
      )
      match ph {
        Some(value) => {
          result.push({
            kind: pptx_attribute(value.element, "type", "obj"),
            index: pptx_placeholder_attribute(value.element, "idx"),
          })
          break
        }
        None => ()
      }
    }
  }
  result
}

///|
fn pptx_shape_transforms(
  pptx_package : @ooxml.OoxmlPackage,
  part : String,
) -> Array[PptxShapeTransform] raise {
  let root = pptx_read_xml(pptx_package, part)
  let tree = pptx_child(pptx_child(Some(root), "cSld"), "spTree")
  let output : Array[PptxShapeTransform] = []
  for shape in pptx_children(tree) {
    let kind = shape.element.name.local_name
    let transform = if kind == "graphicFrame" {
      pptx_child(Some(shape), "xfrm")
    } else {
      let container = if kind == "grpSp" { "grpSpPr" } else { "spPr" }
      pptx_child(pptx_child(Some(shape), container), "xfrm")
    }
    output.push({ kind, transform: pptx_transform_node(transform), })
  }
  output
}

///|
priv struct PptxShapeTransform {
  kind : String
  transform : PptxTransform?
}
