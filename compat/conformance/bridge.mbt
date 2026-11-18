///|
/// Pure API adapter. Filesystem authority remains in the explicit JS caller.
#export_name("write_reference")
pub fn write_reference(write : (String, Bytes) -> Unit) -> Unit {
  let suite = try! @conformance.build_reference()
  try! suite.write_to(fn(path, data) { write(path, data) })
}

///|
#export_name("read_compare")
pub fn read_compare(read : (String) -> Bytes) -> String {
  let suite = try! @conformance.read_from(fn(path) { read(path) })
  let comparisons = try! suite.compare()
  Json::array(comparisons.map(c => c.to_json())).stringify()
}

///|
#export_name("demo_bytes")
pub fn demo_bytes() -> Bytes {
  try! @fixture.demo_bytes()
}

///|
/// Test adapter for independent minimized synthetic inputs.
#export_name("observe_json")
pub fn observe_json(kind : String, bytes : Bytes) -> String {
  (try! @conformance.observe(kind, bytes)).to_json().stringify()
}
