///|
extern "js" fn host_sign(data : Bytes) -> Bytes =
  #|(data) => globalThis.bdfSyntheticCms.sign(data)

///|
extern "js" fn host_verify(data : Bytes) -> Bytes =
  #|(data) => globalThis.bdfSyntheticCms.verify(data)

///|
suberror SyntheticProviderDeclined {
  SyntheticProviderDeclined
}

///|
fn sign_cms(payload : Bytes) -> Bytes raise {
  let der = host_sign(payload)
  if der.length() == 0 {
    raise SyntheticProviderDeclined
  }
  der
}

///|
fn verify_cms(der : Bytes) -> Bytes raise {
  let body = host_verify(der)
  if body.length() == 0 {
    raise SyntheticProviderDeclined
  }
  body
}

///|
#export_name("signature_append")
pub fn signature_append(bdf : Bytes, role : String, note : String) -> Bytes {
  @document.append_signature(
    bdf,
    sign_cms~,
    verify_cms~,
    claims=Some(
      Json::object({ "role": Json::string(role), "note": Json::string(note) }),
    ),
  ) catch {
    _ => b""
  }
}

///|
#export_name("signature_verify")
pub fn signature_verify(bdf : Bytes) -> String {
  let output = @document.verify_signatures(bdf, verify_cms~) catch {
    err =>
      return "ERROR:" +
        (match err {
          @document.UnsignedDocument => "UnsignedDocument"
          @document.DocumentMismatch(_) => "DocumentMismatch"
          @document.VerificationProviderRejected(_) =>
            "VerificationProviderRejected"
          _ => "Other signature error"
        })
  }
  Json::array(
    [
      for signature in output => signature.claims.unwrap_or(Json::null())
    ],
  ).stringify()
}

///|
#export_name("synthetic_bdf")
pub fn synthetic_bdf(title : String, text : Bytes) -> Bytes {
  let writer = @core.DocumentWriter::new(
    meta=Json::object({ "title": Json::string(title) }),
  )
  let repeat = @buffer.Buffer()
  for _ in 0..<4096 {
    repeat.write_byte(42)
  }
  ignore(try! writer.add_part("data", text))
  ignore(try! writer.add_part("data", repeat.to_bytes()))
  try! writer.write_single()
}

///|
#export_name("empty_bdf")
pub fn empty_bdf() -> Bytes {
  try! @core.DocumentWriter::new().write_single()
}
