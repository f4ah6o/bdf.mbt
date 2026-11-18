///|
struct PsPage {
  width : Double
  height : Double
  layers : Array[@core.Layer]
}

///|
fn ps_feature(name : String, entries : String) -> String {
  "%%BeginFeature: *" +
  name +
  "\nmark { << " +
  entries +
  " >> setpagedevice } stopped cleartomark\n%%EndFeature\n"
}

///|
fn ps_pages(
  document : @core.Document,
  options : PostScriptOptions,
) -> Array[PsPage] raise {
  let views : Array[@core.View] = []
  if options.views.length() == 0 {
    for view in document.manifest.views {
      if view.kind == "fixed" || view.kind == "flow" {
        views.push(view)
      }
    }
  } else {
    for id in options.views {
      let mut found = false
      for view in document.manifest.views {
        if view.id == id {
          views.push(view)
          found = true
        }
      }
      if !found {
        raise Invalid("unknown selected view")
      }
    }
  }
  let all : Array[PsPage] = []
  for view in views {
    if view.kind != "fixed" && view.kind != "flow" {
      raise Unsupported("selected view has no fixed/flow pages")
    }
    for page in view.pages {
      if page.width <= 0 ||
        page.height <= 0 ||
        page.width > 32768 ||
        page.height > 32768 {
        raise Invalid("page dimensions")
      }
      ignore(ps_numbers([page.width, page.height]))
      if all.length() >= 1024 {
        raise Limit("page count")
      }
      all.push({ width: page.width, height: page.height, layers: page.layers, })
    }
  }
  let out : Array[PsPage] = []
  match options.pages {
    None =>
      for page in all {
        out.push(page)
      }
    Some(indices) => {
      if indices.length() > 1024 {
        raise Limit("selected pages")
      }
      for index in indices {
        if index == -1 && out.length() > 0 {
          let page = out[out.length() - 1]
          out.push({ ..page, layers: [], })
        } else if index >= 0 && index < all.length() {
          out.push(all[index])
        }
      }
    }
  }
  if out.length() == 0 {
    raise Invalid("document has no selected pages")
  }
  out
}

///|
const PS_PROLOG : String =
  #|/bdf 64 dict def bdf begin
  #|/m /moveto load def /l /lineto load def /c /curveto load def /h /closepath load def
  #|/re { 4 2 roll moveto 1 index 0 rlineto 0 exch rlineto neg 0 rlineto closepath } bind def
  #|/f /fill load def /f* /eofill load def /S /stroke load def /n /newpath load def
  #|/W /clip load def /W* /eoclip load def
  #|/q /gsave load def /Q /grestore load def /cm { 6 array astore concat } bind def
  #|/w /setlinewidth load def /J /setlinecap load def /j /setlinejoin load def /M /setmiterlimit load def
  #|/d /setdash load def /rg /setrgbcolor load def /g /setgray load def
  #|end

///|
/// Writes real Level3 PostScript. No process, printer or filesystem access.
/// Unsupported compositing fails by default; opt-in omissions are never fidelity claims.
pub fn write(
  document : @core.Document,
  options~ : PostScriptOptions = PostScriptOptions::new(),
) -> PostScriptResult raise {
  if options.max_output_bytes < 1024 ||
    options.max_output_bytes > 134217728 ||
    options.max_instructions < 1 ||
    options.max_instructions > 4194304 {
    raise Invalid("export budget")
  }
  if options.title.length() > 4096 ||
    options.media_type.length() > 256 ||
    options.views.length() > 128 ||
    options.skip_roles.length() > 128 {
    raise Limit("options length")
  }
  if options.copies < 0 ||
    options.copies > 9999 ||
    options.media_position < 0 ||
    options.media_position > 255 {
    raise Invalid("device option")
  }
  if !ps_has(
      ["", "one-sided", "two-sided-long-edge", "two-sided-short-edge"],
      options.sides,
    ) {
    raise Invalid("sides option")
  }
  let pages = ps_pages(document, options)
  let sheets : Array[(Double, Double, @render.Matrix)] = []
  let mut maxw = 0.0
  let mut maxh = 0.0
  for page in pages {
    let (w, h, m) = match options.place {
      None => (page.width, page.height, (1.0, 0.0, 0.0, -1.0, 0.0, page.height))
      Some(place) => place(page.width, page.height)
    }
    if w <= 0 || h <= 0 || w > 32768 || h > 32768 {
      raise Invalid("sheet dimensions")
    }
    ignore(ps_numbers([w, h]))
    ignore(ps_mul((1, 0, 0, 1, 0, 0), m))
    sheets.push((w, h, m))
    maxw = ps_max(maxw, w)
    maxh = ps_max(maxh, h)
  }
  let writer : PsWriter = {
    out: StringBuilder(),
    document,
    options,
    warnings: [],
    fonts: PsTextCache::new(),
    active: Map([]),
    images: Map([]),
    image_errors: Map([]),
    objects: Map([]),
    paths: Map([]),
    cached_bytes: 0,
    cached_commands: 0,
    gs: PsState::new(),
    output: 0,
    instructions: 0,
  }
  writer.emit(
    "%!PS-Adobe-3.0\n%%Creator: bdf.mbt export/postscript\n%%Title: " +
    ps_string(options.title) +
    "\n%%LanguageLevel: 3\n%%Pages: " +
    pages.length().to_string() +
    "\n%%BoundingBox: 0 0 " +
    maxw.ceil().to_int().to_string() +
    " " +
    maxh.ceil().to_int().to_string() +
    "\n%%HiResBoundingBox: 0 0 " +
    ps_numbers([maxw, maxh]) +
    "\n%%DocumentData: Clean7Bit\n%%EndComments\n%%BeginProlog\n" +
    PS_PROLOG +
    "\n%%EndProlog\n%%BeginSetup\n",
  )
  if options.copies > 1 {
    writer.emit(
      ps_feature("NumCopies", "/NumCopies " + options.copies.to_string()),
    )
    if options.collate {
      writer.emit(ps_feature("Collate", "/Collate true"))
    }
  }
  match options.sides {
    "one-sided" => writer.emit(ps_feature("Duplex", "/Duplex false"))
    "two-sided-long-edge" =>
      writer.emit(ps_feature("Duplex", "/Duplex true /Tumble false"))
    "two-sided-short-edge" =>
      writer.emit(ps_feature("Duplex", "/Duplex true /Tumble true"))
    _ => ()
  }
  if options.media_type != "" {
    writer.emit(
      ps_feature("MediaType", "/MediaType " + ps_string(options.media_type)),
    )
  }
  if options.media_position > 0 {
    writer.emit(
      ps_feature(
        "MediaPosition",
        "/MediaPosition " + options.media_position.to_string(),
      ),
    )
  }
  writer.emit("bdf begin\n")
  // Font banks are known only after all pages have been walked. Keep the
  // setup prefix separate, while retaining one combined output-byte budget.
  let prefix = writer.out.to_string()
  writer.out = StringBuilder()
  writer.emit("%%EndSetup\n")
  for i in 0..<pages.length() {
    let page = pages[i]
    let (w, h, m) = sheets[i]
    writer.emit(
      "%%Page: " +
      (i + 1).to_string() +
      " " +
      (i + 1).to_string() +
      "\n%%BeginPageSetup\n" +
      ps_feature("PageSize", "/PageSize [" + ps_numbers([w, h]) + "]") +
      "%%EndPageSetup\nq\n",
    )
    writer.gs = PsState::new()
    writer.transform(m)
    writer.emit(
      "0 0 " +
      ps_numbers([page.width, page.height]) +
      " re W n\n1 w 0 J 0 j 10 M [] 0 d\n",
    )
    for layer in page.layers {
      if !ps_has(options.skip_roles, layer.role) {
        writer.object(layer.object, 0)
      }
    }
    writer.emit("Q showpage\n")
  }
  writer.emit(
    "end\n%%Trailer\n%%Pages: " + pages.length().to_string() + "\n%%EOF\n",
  )
  let body = writer.out.to_string()
  writer.out = StringBuilder()
  writer.emit(
    writer.fonts.definitions(options.max_output_bytes - writer.output),
  )
  {
    bytes: @utf8.encode(prefix + writer.out.to_string() + body),
    pages: pages.length(),
    fonts: writer.fonts.count(),
    pictures: 0,
    warnings: writer.warnings,
  }
}

///|
pub fn write_bytes(
  data : Bytes,
  options~ : PostScriptOptions = PostScriptOptions::new(),
) -> PostScriptResult raise {
  if data.length() > 67108864 {
    raise Limit("document input bytes")
  }
  write(@core.open_single(data), options~)
}
