///|
// Chart defaults follow DrawingML, without changing the legacy slide-text defaults.
fn pptx_shared_chart_family(
  ooxml_package : @ooxml.OoxmlPackage,
  major : Bool,
) -> String {
  let fallback = if major { "Calibri Light" } else { "Calibri" }
  let part = match ooxml_package.relationship_of_type("", "/theme") {
    Some(rel) => rel.target
    None => "ppt/theme/theme1.xml"
  }
  if !ooxml_package.has(part) {
    return fallback
  }
  let root = pptx_read_xml(ooxml_package, part) catch { _ => return fallback }
  let latin = pptx_child(
    pptx_child(
      pptx_child(pptx_child(Some(root), "themeElements"), "fontScheme"),
      if major {
        "majorFont"
      } else {
        "minorFont"
      },
    ),
    "latin",
  )
  match latin {
    Some(node) => {
      let family = pptx_attribute(node.element, "typeface", "")
      if family == "" {
        fallback
      } else {
        family
      }
    }
    None => fallback
  }
}

///|
fn pptx_is_chart_namespace(element : @xml.NamespaceElement) -> Bool {
  let uri = element.name.namespace_uri.unwrap_or("")
  uri == "http://schemas.openxmlformats.org/drawingml/2006/chart" ||
  uri == "http://purl.oclc.org/ooxml/drawingml/chart"
}

///|
// The new zero-explosion route requires unambiguous raw XML attributes.
// Keep the legacy projections for all charts that already used them.
fn pptx_pie_has_noncanonical_names(element : @xml.NamespaceElement) -> Bool {
  if element.name.local_name == "explosion" ||
    element.name.local_name == "firstSliceAng" {
    if !pptx_is_chart_namespace(element) {
      return true
    }
  }
  element.attributes.any(attr => {
    if attr.name.prefix is None {
      return false
    }
    // These metadata names are never read as unqualified chart properties.
    let uri = attr.name.namespace_uri.unwrap_or("")
    let name = attr.name.local_name
    let metadata = (
        name == "space" && uri == "http://www.w3.org/XML/1998/namespace"
      ) ||
      (
        name == "id" &&
        (
          uri ==
          "http://schemas.openxmlformats.org/officeDocument/2006/relationships" ||
          uri == "http://purl.oclc.org/ooxml/officeDocument/relationships"
        )
      )
    !metadata ||
    element.attributes.any(other => {
      other.name.local_name == name && other.name.prefix is None
    })
  })
}

///|
fn pptx_shared_chart_node(
  node : PptxXmlNode,
  depth : Int32,
) -> @drawingml.ChartNode raise {
  // The raw tree retains prefixes until the eligibility scan has finished.
  let pending = [node]
  let mut allow_explosion = true
  while pending.pop() is Some(current) {
    if pptx_pie_has_noncanonical_names(current.element) {
      allow_explosion = false
      break
    }
    for child in current.children {
      pending.push(child)
    }
  }
  pptx_shared_chart_copy(node, depth, allow_explosion)
}

///|
fn pptx_shared_chart_copy(
  node : PptxXmlNode,
  depth : Int32,
  allow_explosion : Bool,
  parent~ : String = "",
) -> @drawingml.ChartNode raise {
  if depth > 128 {
    raise PptxInvalid("chart XML depth limit")
  }
  let name = node.element.name.local_name
  let chart_value =
    (name == "tickLblPos" && parent is ("catAx" | "dateAx" | "valAx")) ||
    (name == "barDir" && parent is ("barChart" | "bar3DChart"))
  let attrs : Map[String, String] = Map([])
  if name != "explosion" || allow_explosion {
    for a in node.element.attributes {
      let key = a.name.local_name
      if !chart_value || key != "val" ||
        (a.name.namespace_uri is None && a.name.prefix is None) {
        attrs[key] = a.value
      }
    }
  }
  let children = []
  for child in node.children {
    let projected = pptx_shared_chart_copy(
      child, depth + 1, allow_explosion, parent=name,
    )
    let chart_property = match (name, projected.name) {
      ("catAx" | "dateAx" | "valAx", "tickLblPos")
      | ("barChart" | "bar3DChart", "barDir") => true
      _ => false
    }
    if chart_property && !pptx_is_chart_namespace(child.element) {
      continue
    }
    children.push(projected)
  }
  { name, attrs, text: node.text.to_string(), children }
}

///|
fn pptx_shared_chart_measure(
  ctx : PptxFontContext,
  st : @drawingml.ChartTextStyle,
  text : String,
) -> Double {
  let mut width = 0.0
  for ch in text {
    width += pptx_font_metrics(
        ctx,
        st.family,
        "",
        st.weight,
        if st.italic {
          1
        } else {
          0
        },
        st.size,
        ch.to_int(),
      ).advance +
      st.spacing
  }
  width
}

///|
fn pptx_shared_chart_runs(
  ctx : PptxFontContext,
  object : @core.ObjectBuilder,
  st : @drawingml.ChartTextStyle,
  text : String,
) -> Array[(Int32, String, Double)] {
  let runs : Array[(Int32, String, Double)] = []
  let run = StringBuilder()
  let mut advance = 0.0
  let mut current : PptxFontMetrics? = None
  fn flush() -> Unit {
    if current is Some(metrics) && !run.is_empty() {
      let value = run.to_string()
      let font = pptx_font_ref(
        ctx,
        object,
        metrics.face,
        metrics.choice,
        metrics.record_family,
        metrics.record_weight,
        metrics.record_style,
        value,
      )
      runs.push((font, value, advance))
      advance = 0
      run.reset()
    }
  }
  for ch in text {
    let metrics = pptx_font_metrics(
      ctx,
      st.family,
      "",
      st.weight,
      if st.italic {
        1
      } else {
        0
      },
      st.size,
      ch.to_int(),
    )
    if current is Some(previous) && previous.face != metrics.face {
      flush()
    }
    current = Some(metrics)
    run.write_char(ch)
    advance += metrics.advance + st.spacing
  }
  flush()
  runs
}

///|
fn pptx_shared_chart_label(
  ctx : PptxFontContext,
  object : @core.ObjectBuilder,
  st : @drawingml.ChartTextStyle,
  text : String,
  x : Double,
  y : Double,
  ha : String,
  va : String,
) -> Unit raise {
  if text == "" {
    return
  }
  let width = pptx_shared_chart_measure(ctx, st, text)
  let metrics = pptx_font_metrics(
    ctx,
    st.family,
    "",
    st.weight,
    if st.italic {
      1
    } else {
      0
    },
    st.size,
    120,
  )
  let left = x -
    (match ha {
      "c" => width / 2
      "r" => width
      _ => 0
    })
  let baseline = y +
    (match va {
      "t" => metrics.asc
      "m" => (metrics.asc - metrics.desc) / 2
      "b" => -metrics.desc
      _ => 0
    })
  object.save()
  object.mark(@core.MARK_BOX, "")
  let visible = text.trim_end(chars=" \t\u{3000}").to_owned()
  let mut cursor = left
  for (font, run, advance) in pptx_shared_chart_runs(ctx, object, st, visible) {
    object.font(font, Float::from_double(st.size))
    object.fill_color(st.color)
    if st.spacing != 0 {
      object.text_style(0, 0, 0, Float::from_double(st.spacing))
    }
    object.fill_text(
      run,
      Float::from_double(cursor),
      Float::from_double(baseline),
      Float::from_double(advance),
    )
    cursor += advance
  }
  object.restore()
}

///|
fn pptx_emit_shared_chart(
  ctx : PptxShapeContext,
  shape : PptxXmlNode,
  part : String,
  object : @core.ObjectBuilder,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  figure : Bool,
) -> Bool raise {
  let graphic_data = pptx_child(
    pptx_child(Some(shape), "graphic"),
    "graphicData",
  )
  guard graphic_data is Some(graphic_data) else { return false }
  // The existing tolerant path continues to handle missing/foreign dispatch URIs.
  if pptx_attribute(graphic_data.element, "uri", "") !=
    "http://schemas.openxmlformats.org/drawingml/2006/chart" {
    return false
  }
  let chart_node = pptx_child(Some(graphic_data), "chart")
  guard chart_node is Some(chart_node) else { return false }
  let rid = pptx_attribute_any(chart_node.element, "id", "")
  let mut target = ""
  for rel in ctx.pptx_package.relationships(part) {
    if rel.id == rid {
      target = rel.target
    }
  }
  if target == "" {
    return false
  }
  let data = ctx.pptx_package.read(target)
  if data.length() > 8388608 {
    raise PptxInvalid("chart part byte limit")
  }
  let root = pptx_shared_chart_node(
    pptx_parse_xml(@utf8.decode_lossy(data[:], ignore_bom=true)),
    0,
  )
  if @drawingml.chart_needs_legacy(root, axis_titles=false, leader_lines=false) {
    return false
  }
  guard @drawingml.parse_chart(root) is Some(model) else { return false }
  if !model.has_drawable_plot() && @drawingml.chart_needs_legacy(root) {
    return false
  }
  fn resolved(st : @drawingml.ChartTextStyle) -> @drawingml.ChartTextStyle {
    let family = match st.family {
      "+mn-lt" => pptx_shared_chart_family(ctx.pptx_package, false)
      "+mj-lt" => pptx_shared_chart_family(ctx.pptx_package, true)
      "+mn-ea" =>
        if ctx.theme_fonts.minor_ea == "" {
          pptx_shared_chart_family(ctx.pptx_package, false)
        } else {
          ctx.theme_fonts.minor_ea
        }
      "+mj-ea" =>
        if ctx.theme_fonts.major_ea == "" {
          pptx_shared_chart_family(ctx.pptx_package, true)
        } else {
          ctx.theme_fonts.major_ea
        }
      _ => st.family
    }
    { ..st, family, }
  }
  let options : @drawingml.ChartRenderOptions = {
    theme: ctx.theme,
    default_family: pptx_shared_chart_family(ctx.pptx_package, false),
    measure: fn(st, text) {
      pptx_shared_chart_measure(ctx.font_ctx, resolved(st), text)
    },
    ascent: fn(st) {
      let st = resolved(st)
      pptx_font_metrics(
        ctx.font_ctx,
        st.family,
        "",
        st.weight,
        if st.italic {
          1
        } else {
          0
        },
        1,
        120,
      ).asc
    },
    descent: fn(st) {
      let st = resolved(st)
      pptx_font_metrics(
        ctx.font_ctx,
        st.family,
        "",
        st.weight,
        if st.italic {
          1
        } else {
          0
        },
        1,
        120,
      ).desc
    },
    label: (obj, st, text, x, y, ha, va) => {
      pptx_shared_chart_label(
        ctx.font_ctx,
        obj,
        resolved(st),
        text,
        x,
        y,
        ha,
        va,
      )
    },
    title_vertical_metrics: fn(st, ch) {
      let st = resolved(st)
      let glyph = pptx_font_metrics(
        ctx.font_ctx,
        st.family,
        "",
        st.weight,
        if st.italic {
          1
        } else {
          0
        },
        1,
        ch.to_int(),
      )
      (glyph.asc, glyph.desc)
    },
    title_runs: (obj, st, text) => {
      pptx_shared_chart_runs(ctx.font_ctx, obj, resolved(st), text)
    },
    figure,
    draw_axis_titles: false,
    axis_title_embedded: false,
    table_id: "",
  }
  if !@drawingml.chart_fits(model, width, options, height~, origin=(x, y)) {
    return false
  }
  let mut table_id = ""
  if !figure {
    if model.table() is Some(table) {
      let mut index = 1
      while ctx.warned.contains("shared-chart-table-" + index.to_string()) {
        index += 1
      }
      table_id = "chart-" + index.to_string()
      @drawingml.store_chart_table(
        ctx.writer,
        table,
        table_id,
        model.title(),
        "slides",
        ctx.link_page,
      )
      ctx.warned["shared-chart-table-" + index.to_string()] = true
    }
  }
  let options = { ..options, table_id, }
  @drawingml.render_chart(model, object, x, y, width, height, options)
  for warning in model.warnings {
    if !ctx.warned.contains(warning) {
      ctx.warned[warning] = true
      ctx.warnings.push(warning)
    }
  }
  true
}
