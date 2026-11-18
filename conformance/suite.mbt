///|
pub const FORMAT : String = "bdf-conformance/1"

///|
pub(all) struct Case {
  id : String
  kind : String
  input : String
  note : String
  expect : Expect
}

///|
pub(all) struct Artifact {
  path : String
  data : Bytes
}

///|
pub(all) struct Comparison {
  id : String
  matches : Bool
  expected : Expect
  actual : Expect
}

///|
pub struct Suite {
  priv manifest : Bytes
  priv entries : Array[Case]
  priv inputs : Map[String, Bytes]
}

///|
fn json_object(value : Json) -> Map[String, Json] raise {
  match value {
    Json::Object(fields) => fields
    _ => fail("conformance: expected JSON object")
  }
}

///|
fn string_field(
  fields : Map[String, Json],
  key : String,
  default~ : String = "",
) -> String raise {
  match fields.get(key) {
    Some(Json::String(value)) => value
    None => default
    _ => fail("conformance: expected string " + key)
  }
}

///|
fn bool_field(fields : Map[String, Json], key : String) -> Bool raise {
  match fields.get(key) {
    Some(Json::True) => true
    Some(Json::False) | None => false
    _ => fail("conformance: expected boolean " + key)
  }
}

///|
fn int_field(fields : Map[String, Json], key : String) -> Int32? raise {
  match fields.get(key) {
    None => None
    Some(Json::Number(n, ..)) => {
      if n < 0.0 || n > 2147483647.0 || n != n.to_int().to_double() {
        fail("conformance: invalid integer " + key)
      }
      Some(n.to_int())
    }
    _ => fail("conformance: expected integer " + key)
  }
}

///|
fn array_field(fields : Map[String, Json], key : String) -> Array[Json] raise {
  match fields.get(key) {
    Some(Json::Array(value)) => value
    None => []
    _ => fail("conformance: expected array " + key)
  }
}

///|
fn parse_expect(value : Json) -> Expect raise {
  let f = json_object(value)
  let views : Array[ViewExpect] = []
  for value in array_field(f, "views") {
    let v = json_object(value)
    views.push({
      id: string_field(v, "id"),
      kind: string_field(v, "kind"),
      pages: int_field(v, "pages").unwrap_or(0),
    })
  }
  let reads : Array[ReadExpect] = []
  for value in array_field(f, "reads") {
    let r = json_object(value)
    let status = string_field(r, "read")
    if status != "ok" && status != "error" {
      fail("conformance: invalid read status")
    }
    reads.push({
      hash: string_field(r, "h"),
      read: status,
      size: int_field(r, "size"),
    })
  }
  {
    open: string_field(f, "open"),
    locked: bool_field(f, "locked"),
    views,
    parts: int_field(f, "parts"),
    reads,
    all_parts: bool_field(f, "allParts"),
    decode: string_field(f, "decode"),
    walk: string_field(f, "walk"),
    instructions: int_field(f, "instructions"),
    paths: int_field(f, "paths"),
    message: string_field(f, "message"),
  }
}

///|
fn safe_input_path(path : String) -> Bool {
  if !path.has_prefix("inputs/") ||
    !path.has_suffix(".bin") ||
    path.length() > 240 ||
    path.length() < 12 {
    return false
  }
  for c in path[7:].to_owned() {
    if !((c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_' ||
      c == '.') {
      return false
    }
  }
  !path.contains("..")
}

///|
fn parse_cases(data : Bytes) -> Array[Case] raise {
  if data.length() > 4194304 {
    fail("conformance: suite manifest too large")
  }
  let fields = json_object(@json.parse(@utf8.decode(data)))
  if string_field(fields, "format") != FORMAT ||
    int_field(fields, "bdf") != Some(1) ||
    int_field(fields, "opset") != Some(1) {
    fail("conformance: unsupported suite format/version")
  }
  if string_field(fields, "generator") == "" {
    fail("conformance: missing generator")
  }
  let raw = match fields.get("cases") {
    Some(Json::Array(values)) => values
    _ => fail("conformance: required cases array")
  }
  if raw.length() > 4096 {
    fail("conformance: too many cases")
  }
  let seen : Map[String, Bool] = {}
  let paths : Map[String, Bool] = {}
  let entries : Array[Case] = []
  for value in raw {
    let f = json_object(value)
    let id = string_field(f, "id")
    let kind = string_field(f, "kind")
    let path = string_field(f, "input")
    if id == "" || id.length() > 240 || seen.contains(id) {
      fail("conformance: invalid or duplicate case ID")
    }
    if kind != "single" && kind != "object" && kind != "paths" {
      fail("conformance: unknown case kind")
    }
    if !safe_input_path(path) || paths.contains(path) {
      fail("conformance: unsafe or duplicate input path")
    }
    seen[id] = true
    paths[path] = true
    let expect = match f.get("expect") {
      Some(e) => parse_expect(e)
      None => fail("conformance: missing expectation")
    }
    if expect.verdict() != "ok" && expect.verdict() != "error" {
      fail("conformance: missing expectation verdict")
    }
    if (kind == "single" && expect.open == "") ||
      (kind != "single" && expect.decode == "") {
      fail("conformance: wrong expectation kind")
    }
    entries.push({
      id,
      kind,
      input: path,
      note: string_field(f, "note"),
      expect,
    })
  }
  entries
}

///|
/// Read only validated flat inputs/ paths. The adapter owns physical path,
/// symlink and file-size-before-read enforcement. Callback errors propagate.
pub fn read_from(read : (String) -> Bytes raise) -> Suite raise {
  let manifest = read("suite.json")
  let entries = parse_cases(manifest)
  let inputs : Map[String, Bytes] = {}
  let mut total = 0
  for c in entries {
    let data = read(c.input)
    if data.length() > 16777216 || data.length() > 67108864 - total {
      fail("conformance: input byte limit exceeded")
    }
    total += data.length()
    inputs[c.input] = data
  }
  { manifest, entries, inputs, }
}

///|
/// The pinned reference's expected behavior, not expectations rewritten to
/// match the current reader. Use compare() to see current-reader differences.
pub fn build_reference() -> Suite raise {
  let r = @core.Reader::new(reference_blob)
  let manifest = r.take(r.u32())
  let inputs : Map[String, Bytes] = { "suite.json": manifest }
  let count = r.u32()
  if count > 4096 {
    fail("conformance: invalid embedded reference")
  }
  for _ in 0..<count {
    let path = @utf8.decode(r.take(r.u32()))
    if inputs.contains(path) {
      fail("conformance: duplicate embedded input")
    }
    inputs[path] = r.take(r.u32())
  }
  if r.remaining() != 0 {
    fail("conformance: trailing embedded reference bytes")
  }
  read_from(fn(path) {
    match inputs.get(path) {
      Some(data) => data
      None => fail("conformance: missing embedded input")
    }
  })
}

///|
pub fn Suite::json_bytes(self : Suite) -> Bytes {
  self.manifest
}

///|
/// Returns independent typed cases; caller array edits cannot mutate the suite.
pub fn Suite::cases(self : Suite) -> Array[Case] raise {
  parse_cases(self.manifest)
}

///|
pub fn Suite::input(self : Suite, path : String) -> Bytes raise {
  match self.inputs.get(path) {
    Some(data) => data
    None => fail("conformance: unknown input")
  }
}

///|
pub fn Suite::artifacts(self : Suite) -> Array[Artifact] {
  let paths = self.inputs.keys().collect()
  paths.sort()
  let out = paths.map(path => Artifact::{ path, data: self.inputs[path], })
  out.push({ path: "suite.json", data: self.manifest, })
  out
}

///|
/// Publish the manifest last. This is not an atomic filesystem transaction;
/// an adapter must choose rollback/overwrite behavior. Errors are not swallowed.
pub fn Suite::write_to(
  self : Suite,
  write : (String, Bytes) -> Unit raise,
) -> Unit raise {
  for artifact in self.artifacts() {
    write(artifact.path, artifact.data)
  }
}

///|
fn normative(e : Expect) -> Json {
  { ..e, message: "", }.to_json()
}

///|
pub fn Suite::compare(self : Suite) -> Array[Comparison] raise {
  let out : Array[Comparison] = []
  for c in self.cases() {
    let actual = observe(c.kind, self.input(c.input))
    out.push({
      id: c.id,
      matches: normative(actual) == normative(c.expect),
      expected: c.expect,
      actual,
    })
  }
  out
}

///|
pub fn Comparison::to_json(self : Comparison) -> Json {
  Json::object({
    "id": Json::string(self.id),
    "matches": Json::boolean(self.matches),
    "expected": self.expected.to_json(),
    "actual": self.actual.to_json(),
  })
}

///|
/// Add a caller-owned case with an explicit expected result. Unlike the pinned
/// reference, additions are checked against this reader; they cannot silently
/// replace a reference case or turn an observed mismatch into an expectation.
pub fn Suite::with_case(self : Suite, case : Case, data : Bytes) -> Suite raise {
  let fields = json_object(@json.parse(@utf8.decode(self.manifest)))
  let cases = array_field(fields, "cases")
  cases.push(Json::object({
    "id": Json::string(case.id),
    "kind": Json::string(case.kind),
    "input": Json::string(case.input),
    "note": Json::string(case.note),
    "expect": case.expect.to_json(),
  }))
  fields["cases"] = Json::array(cases)
  fields["generator"] = Json::string("bdf-moonbit/reference-plus-caller")
  let manifest = @utf8.encode(Json::object(fields).stringify())
  // Validate all paths/IDs before observing or accepting any new bytes.
  ignore(parse_cases(manifest))
  if data.length() > 16777216 {
    fail("conformance: input byte limit exceeded")
  }
  let actual = observe(case.kind, data)
  if normative(actual) != normative(case.expect) {
    fail("conformance: caller expectation mismatch")
  }
  read_from(fn(path) raise {
    if path == "suite.json" { manifest }
    else if path == case.input { data }
    else { self.input(path) }
  })
}
