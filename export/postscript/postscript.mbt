// BDF PostScript exporter. Based on shibukawa/bdf a5e4d7a6 vector/psbdf
// and vector/internal/export. See licenses/Shibukawa-bdf.txt.

///|
pub(all) enum UnsupportedPolicy {
  Reject
  OmitWithWarnings
}

///|
pub(all) struct PostScriptOptions {
  views : Array[String]
  pages : Array[Int32]?
  skip_roles : Array[String]
  gray : Bool
  title : String
  copies : Int32
  collate : Bool
  sides : String
  media_type : String
  media_position : Int32
  fallback_font : Bytes?
  place : ((Double, Double) -> (Double, Double, @render.Matrix))?
  unsupported : UnsupportedPolicy
  max_output_bytes : Int32
  max_instructions : Int32
}

///|
pub fn PostScriptOptions::new() -> PostScriptOptions {
  {
    views: [],
    pages: None,
    skip_roles: [],
    gray: false,
    title: "",
    copies: 0,
    collate: false,
    sides: "",
    media_type: "",
    media_position: 0,
    fallback_font: None,
    place: None,
    unsupported: Reject,
    max_output_bytes: 67108864,
    max_instructions: 1048576,
  }
}

///|
pub(all) struct PostScriptResult {
  bytes : Bytes
  pages : Int32
  /// Number of distinct font programs whose outlines were written (not Type3 fonts).
  fonts : Int32
  pictures : Int32
  warnings : Array[String]
}

///|
pub suberror PostScriptError {
  Invalid(String)
  Unsupported(String)
  Limit(String)
}

///|
fn ps_num(value : Double) -> String raise {
  if value.is_nan() || value.is_inf() || value.abs() > 1.0e12 {
    raise Invalid("nonfinite or oversized numeric operand")
  }
  if value.abs() < 0.000000001 {
    "0"
  } else {
    value.to_string()
  }
}

///|
fn ps_numbers(values : Array[Double]) -> String raise {
  let out : Array[String] = []
  for value in values {
    out.push(ps_num(value))
  }
  out.join(" ")
}

///|
fn ps_string(text : String) -> String {
  let out = StringBuilder()
  out.write_string("(")
  for byte in @utf8.encode(text) {
    let c = byte.to_int()
    if c == 40 || c == 41 || c == 92 {
      out.write_char('\\')
      out.write_char(c.unsafe_to_char())
    } else if c < 32 || c > 126 {
      out.write_char('\\')
      out.write_char((48 + (c >> 6)).unsafe_to_char())
      out.write_char((48 + ((c >> 3) & 7)).unsafe_to_char())
      out.write_char((48 + (c & 7)).unsafe_to_char())
    } else {
      out.write_char(c.unsafe_to_char())
    }
  }
  out.write_string(")")
  out.to_string()
}

///|
fn ps_has(values : Array[String], value : String) -> Bool {
  values.any(v => v == value)
}

///|
fn ps_matrix(m : @render.Matrix) -> String raise {
  let (a, b, c, d, e, f) = m
  ps_numbers([a, b, c, d, e, f])
}

///|
fn ps_mul(a : @render.Matrix, b : @render.Matrix) -> @render.Matrix raise {
  let (a0, a1, a2, a3, a4, a5) = a
  let (b0, b1, b2, b3, b4, b5) = b
  let m = (
    a0 * b0 + a2 * b1,
    a1 * b0 + a3 * b1,
    a0 * b2 + a2 * b3,
    a1 * b2 + a3 * b3,
    a0 * b4 + a2 * b5 + a4,
    a1 * b4 + a3 * b5 + a5,
  )
  ignore(ps_matrix(m))
  let (x0, x1, x2, x3, _, _) = m
  let determinant = x0 * x3 - x1 * x2
  if determinant.is_nan() || determinant.is_inf() || determinant.abs() < 1.0e-18 {
    raise Invalid("singular transform")
  }
  m
}
