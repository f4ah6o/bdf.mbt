// DXF-local style resolution. Adapted from upstream text.go (MIT).

///|
fn dxf_style(drawing : DxfDrawing, name : String) -> DxfEntity {
  match drawing.styles.get(name.to_upper()) {
    Some(style) => style
    None =>
      drawing.styles
      .get("STANDARD")
      .unwrap_or({ typ: "STYLE", tags: [], kids: [], })
  }
}

///|
fn dxf_font_spec(style : DxfEntity) -> @cad.FontSpec {
  let file = dxf_trim(style.str(3))
  let path = file.replace(old="\\", new="/")
  let parts = path.split("/").to_array()
  let base = parts[parts.length() - 1].to_owned()
  let lower = base.to_lower()
  let mut family = ""
  let mut bold = false
  let mut italic = false
  let mut acad = false
  for tag in style.tags {
    if tag.code == 1001 {
      acad = tag.s == "ACAD"
    }
    if acad && tag.code == 1000 && family == "" {
      family = tag.s
    }
    if acad && tag.code == 1071 {
      let flags = tag.f.to_int()
      italic = (flags & 0x1000000) != 0
      bold = (flags & 0x2000000) != 0
    }
  }
  if family == "" {
    if lower.has_suffix(".ttf") ||
      lower.has_suffix(".ttc") ||
      lower.has_suffix(".otf") {
      let name = lower[:lower.length() - 4].to_owned()
      let mut known = true
      family = match name {
        "arial" => "Arial"
        "arialbd" => "Arial"
        "ariali" => "Arial"
        "arialbi" => "Arial"
        "arialn" => "Arial Narrow"
        "arialuni" => "Arial Unicode MS"
        "times" => "Times New Roman"
        "timesbd" => "Times New Roman"
        "timesi" => "Times New Roman"
        "timesbi" => "Times New Roman"
        "cour" => "Courier New"
        "courbd" => "Courier New"
        "couri" => "Courier New"
        "calibri" => "Calibri"
        "cambria" => "Cambria"
        "verdana" => "Verdana"
        "tahoma" => "Tahoma"
        "segoeui" => "Segoe UI"
        "century" => "Century"
        "georgia" => "Georgia"
        "consola" => "Consolas"
        "msgothic" => "MS Gothic"
        "msmincho" => "MS Mincho"
        "meiryo" => "Meiryo"
        "meiryob" => "Meiryo"
        "yugothm" => "Yu Gothic"
        "yugothr" => "Yu Gothic"
        "yugothb" => "Yu Gothic"
        "yugothl" => "Yu Gothic"
        "yumin" => "Yu Mincho"
        "yuminl" => "Yu Mincho"
        "yumindb" => "Yu Mincho"
        "simsun" => "SimSun"
        "simhei" => "SimHei"
        "msyh" => "Microsoft YaHei"
        "msjh" => "Microsoft JhengHei"
        "mingliu" => "MingLiU"
        "malgun" => "Malgun Gothic"
        "gulim" => "Gulim"
        "batang" => "Batang"
        _ => { known = false; base[:base.length() - 4].to_owned() }
      }
      if known {
      bold = bold ||
        name.has_suffix("bd") ||
        name.has_suffix("bi") ||
        name == "meiryob" ||
        name == "yugothb"
      italic = italic ||
        (name.has_suffix("i") && name != "yumin" && name != "msyh")
      }
    } else if lower.has_suffix(".shx") || dxf_is_shx(lower) || lower == "" {
      italic = italic || lower.contains("italic") || lower.contains("script")
    } else {
      family = file
    }
  }
  let big = dxf_trim(style.str(4)).to_lower()
  let east = if big == "" {
    ""
  } else if big.contains("gbc") || big.contains("hz") || big.contains("chinese") {
    "SimSun"
  } else if big.contains("whg") || big.contains("kor") {
    "Gulim"
  } else {
    "MS Gothic"
  }
  @cad.FontSpec::new(family~, east_asian=east, bold~, italic~)
}

///|
fn dxf_is_shx(name : String) -> Bool {
  match name {
    "txt"
    | "simplex"
    | "romans"
    | "romand"
    | "romanc"
    | "romant"
    | "complex"
    | "italic"
    | "italicc"
    | "italict"
    | "isocp"
    | "isocp2"
    | "isocp3"
    | "isoct"
    | "isoct2"
    | "isoct3"
    | "gothice"
    | "gothicg"
    | "gothici"
    | "greekc"
    | "greeks"
    | "monotxt"
    | "scriptc"
    | "scripts"
    | "syastro"
    | "symap"
    | "symath"
    | "symeteo"
    | "symusic"
    | "extfont"
    | "extfont2" => true
    _ => false
  }
}
