///|
#export_name("write_ps")
pub fn write_ps(bytes : Bytes, omit : Bool, gray : Bool) -> Bytes {
  let options = {
    ..@postscript.PostScriptOptions::new(),
    unsupported: if omit {
      @postscript.OmitWithWarnings
    } else {
      @postscript.Reject
    },
    gray,
  }
  (try! @postscript.write_bytes(bytes, options~)).bytes
}

///|
#export_name("report_ps")
pub fn report_ps(bytes : Bytes, omit : Bool, gray : Bool) -> String {
  let options = {
    ..@postscript.PostScriptOptions::new(),
    unsupported: if omit {
      @postscript.OmitWithWarnings
    } else {
      @postscript.Reject
    },
    gray,
  }
  let r = try! @postscript.write_bytes(bytes, options~)
  Json::object({
    "pages": Json::number(r.pages.to_double()),
    "fonts": Json::number(r.fonts.to_double()),
    "pictures": Json::number(r.pictures.to_double()),
    "warnings": Json::array(r.warnings.map(Json::string)),
  }).stringify()
}

///|
#export_name("write_ps_fallback")
pub fn write_ps_fallback(
  bytes : Bytes,
  fallback : Bytes,
  omit : Bool,
  gray : Bool,
  max_output : Int32,
) -> Bytes {
  let options = {
    ..@postscript.PostScriptOptions::new(),
    fallback_font: if fallback.length() == 0 {
      None
    } else {
      Some(fallback)
    },
    unsupported: if omit {
      @postscript.OmitWithWarnings
    } else {
      @postscript.Reject
    },
    gray,
    max_output_bytes: max_output,
  }
  (try! @postscript.write_bytes(bytes, options~)).bytes
}
