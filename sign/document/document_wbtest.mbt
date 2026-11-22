///|
fn sign_test_body(
  title : String,
  content~ : Bytes = b"neutral sample content",
) -> Bytes raise {
  let writer = @core.DocumentWriter::new(
    meta=Json::object({ "title": Json::string(title) }),
  )
  ignore(writer.add_part("data", content))
  writer.add_view(
    Json::object({
      "id": Json::string("plain"),
      "kind": Json::string("fixed"),
      "pages": Json::array([]),
    }),
  )
  writer.write_single()
}

///|
fn stub_provider(input : Bytes) -> Bytes raise {
  input
}

///|
fn[A] sign_test_result(
  f : () -> A raise SignatureError,
) -> Result[A, SignatureError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
test "strict contracts independently bind manifest, stored part and preceding records" {
  let body = sign_test_body("synthetic title")
  let one = append_signature(
    body,
    sign_cms=stub_provider,
    verify_cms=stub_provider,
    claims=Some(Json::object({ "role": Json::string("作成者") })),
  )
  assert_eq(one[:body.length()].to_owned(), body)
  let two = append_signature(
    one,
    sign_cms=stub_provider,
    verify_cms=stub_provider,
    claims=Some(Json::object({ "role": Json::string("reviewer") })),
  )
  let verified = verify_signatures(two, verify_cms=stub_provider)
  assert_eq(verified.length(), 2)
  assert_eq(verified[1].index, 1)
  assert_eq(
    verified[0].claims,
    Some(Json::object({ "role": Json::string("作成者") })),
  )
  let a = parse_signature_trailer(one)
  let b = parse_signature_trailer(two)
  assert_eq(a.signatures[0], b.signatures[0])
  assert_eq(verified[1].der_sha256, @core.sha256_hex(b.signatures[1]))
  let first = strict_json(b.signatures[0])
  let second = strict_json(b.signatures[1])
  guard first is Object(f) && second is Object(s) else {
    fail("expected objects")
  }
  assert_eq(f.get("previous"), Some(Json::array([])))
  assert_eq(
    s.get("previous"),
    Some(Json::array([Json::string(@core.sha256_hex(a.signatures[0]))])),
  )
  assert_eq(f.get("manifest"), s.get("manifest"))
  assert_eq(f.get("parts"), s.get("parts"))
  // A valid older prefix is valid as-is; no external inventory is implied.
  assert_eq(verify_signatures(one, verify_cms=stub_provider).length(), 1)
  let changed = sign_test_body("synthetic user edit")
  let wrong_file = encode_appended(
    parse_signature_trailer(changed),
    a.signatures[0],
  )
  assert_true(
    sign_test_result(() => {
      verify_signatures(wrong_file, verify_cms=stub_provider)
    })
    is Err(DocumentMismatch(0)),
  )
  let tail_only = encode_appended(
    parse_signature_trailer(body),
    b.signatures[1],
  )
  assert_true(
    sign_test_result(() => {
      verify_signatures(tail_only, verify_cms=stub_provider)
    })
    is Err(DocumentMismatch(0)),
  )
}

///|
test "digest is based on stored data and offsets are removed from the canonical manifest only" {
  let repeats = @buffer.Buffer()
  for _ in 0..<3000 {
    repeats.write_byte(0x2a)
  }
  let repeated = repeats.to_bytes()
  let body = sign_test_body("compressible part", content=repeated)
  let doc = @core.open_single(body)
  let p = doc.manifest.parts[0]
  assert_eq(p.encoding, "deflate-raw")
  let base = doc.header.manifest_offset + doc.header.manifest_length
  let stored = body[base + p.offset:base + p.offset + p.length].to_owned()
  let g = document_fingerprints(body)
  assert_eq(g.parts, [@core.sha256_hex(stored)])
  assert_true(g.parts[0] != @core.sha256_hex(repeated))
  let altered = @buffer.Buffer()
  altered.write_bytes(body[:base + p.offset].to_owned())
  altered.write_byte(stored[0] ^ 1)
  altered.write_bytes(stored[1:].to_owned())
  altered.write_bytes(body[base + p.offset + p.length:].to_owned())
  let changed = document_fingerprints(altered.to_bytes())
  assert_eq(changed.manifest, g.manifest)
  assert_true(changed.parts != g.parts)
}

///|
test "zero parts follow Go nullable parts and remain strictly signed" {
  let empty = @core.DocumentWriter::new().write_single()
  let signed = append_signature(
    empty,
    sign_cms=stub_provider,
    verify_cms=stub_provider,
  )
  let record = parse_signature_trailer(signed).signatures[0]
  guard strict_json(record) is Object(f) else { fail("expected payload") }
  assert_eq(f.get("parts"), Some(Json::null()))
  assert_eq(verify_signatures(signed, verify_cms=stub_provider).length(), 1)
}

///|
test "invalid and unsigned framing never invokes a provider" {
  let body = sign_test_body("synthetic title")
  let mut calls = 0
  let count = fn(_ : Bytes) raise {
    calls += 1
    b""
  }
  assert_true(
    sign_test_result(() => verify_signatures(body, verify_cms=count))
    is Err(UnsignedDocument),
  )
  let malformed = body +
    b"\x00\x00\x00\x00bdfs\x01\x00\x11\x00\x04\x00\x00\x00\x00\x00\x00\x00"
  assert_true(
    sign_test_result(() => verify_signatures(malformed, verify_cms=count))
    is Err(LimitExceeded("signature count")),
  )
  let wrong_version = body +
    b"\x01\x00\x00\x00xbdfs\x02\x00\x01\x00\x05\x00\x00\x00\x00\x00\x00\x00"
  assert_true(
    sign_test_result(() => verify_signatures(wrong_version, verify_cms=count))
    is Err(InvalidTrailer),
  )
  let high_length = body +
    b"\x01\x00\x00\x00xbdfs\x01\x00\x01\x00\x05\x00\x00\x00\x01\x00\x00\x00"
  assert_true(
    sign_test_result(() => verify_signatures(high_length, verify_cms=count))
    is Err(InvalidTrailer),
  )
  assert_true(
    sign_test_result(() => {
      append_signature(
        body,
        sign_cms=count,
        verify_cms=count,
        claims=Some(Json::string("not an object")),
      )
    })
    is Err(InvalidClaim),
  )
  assert_eq(calls, 0)
}

///|
test "require re-verification of the returned DER and fail safe on provider exceptions" {
  let body = sign_test_body("test document")
  let signer = fn(_ : Bytes) raise { fail("simulated signer refusal") }
  let verifier = fn(_ : Bytes) raise { fail("simulated verifier refusal") }
  assert_true(
    sign_test_result(() => {
      append_signature(body, sign_cms=signer, verify_cms=stub_provider)
    })
    is Err(SigningProviderRejected),
  )
  assert_true(
    sign_test_result(() => {
      append_signature(body, sign_cms=stub_provider, verify_cms=verifier)
    })
    is Err(VerificationProviderRejected(0)),
  )
  assert_true(
    sign_test_result(() => {
      append_signature(body, sign_cms=stub_provider, verify_cms=fn(_) raise {
        b"alternative approved payload"
      })
    })
    is Err(DocumentMismatch(0)),
  )
  let signed = append_signature(
    body,
    sign_cms=stub_provider,
    verify_cms=stub_provider,
  )
  assert_true(
    sign_test_result(() => verify_signatures(signed, verify_cms=verifier))
    is Err(VerificationProviderRejected(0)),
  )
  let mut sign_calls = 0
  let counting = fn(input : Bytes) raise {
    sign_calls += 1
    input
  }
  assert_true(
    sign_test_result(() => {
      append_signature(signed, sign_cms=counting, verify_cms=verifier)
    })
    is Err(VerificationProviderRejected(0)),
  )
  assert_eq(sign_calls, 0)
}

///|
test "the sixteenth signature verifies but appending a seventeenth never calls providers" {
  let body = sign_test_body("bounded chain")
  let mut signed = body
  for _ in 0..<16 {
    signed = append_signature(
      signed,
      sign_cms=stub_provider,
      verify_cms=stub_provider,
    )
  }
  assert_eq(verify_signatures(signed, verify_cms=stub_provider).length(), 16)
  let mut calls = 0
  let count = fn(v : Bytes) raise {
    calls += 1
    v
  }
  assert_true(
    sign_test_result(() => {
      append_signature(signed, sign_cms=count, verify_cms=count)
    })
    is Err(LimitExceeded("signature count")),
  )
  assert_eq(calls, 0)
}

///|
test "declined, empty and oversized outputs do not advance the signature chain" {
  let body = sign_test_body("bounded providers")
  let mut verify_calls = 0
  let verify = fn(v : Bytes) raise {
    verify_calls += 1
    v
  }
  let empty = fn(_ : Bytes) raise { b"" }
  let large = @buffer.Buffer(capacity=DerLimit + 1)
  for _ in 0..<(DerLimit + 1) {
    large.write_byte(1)
  }
  let oversize = large.to_bytes()
  assert_true(
    sign_test_result(() => {
      append_signature(body, sign_cms=empty, verify_cms=verify)
    })
    is Err(LimitExceeded("one CMS DER output")),
  )
  assert_true(
    sign_test_result(() => {
      append_signature(
        body,
        sign_cms=fn(_) raise { oversize },
        verify_cms=verify,
      )
    })
    is Err(LimitExceeded("one CMS DER output")),
  )
  assert_eq(verify_calls, 0)
  let valid = append_signature(
    body,
    sign_cms=stub_provider,
    verify_cms=stub_provider,
  )
  assert_true(
    sign_test_result(() => {
      verify_signatures(valid, verify_cms=fn(_) raise { oversize })
    })
    is Err(LimitExceeded("CMS authenticated payload bytes")),
  )
}

///|
test "a non-object or excessively large claims value is rejected before signing" {
  let body = sign_test_body("bounded claims")
  let bytes = StringBuilder()
  for _ in 0..<ClaimsLimit {
    bytes.write_char('a')
  }
  let big = Some(Json::object({ "note": Json::string(bytes.to_string()) }))
  let mut calls = 0
  let count = fn(v : Bytes) raise {
    calls += 1
    v
  }
  assert_true(
    sign_test_result(() => {
      append_signature(body, sign_cms=count, verify_cms=count, claims=big)
    })
    is Err(LimitExceeded("canonical claims bytes")),
  )
  assert_eq(calls, 0)
}

///|
fn sign_test_plain_manifest(parts : String) -> Bytes {
  let raw = @utf8.encode(
    "{\"bdf\":1,\"opset\":1,\"parts\":" + parts + ",\"views\":[]}",
  )
  let output = @buffer.Buffer()
  output.write_bytes(b"bdf\x00\x01\x00\x00\x00\x20\x00\x00\x00\x00\x00\x00\x00")
  output.write_uint_le(raw.length().reinterpret_as_uint())
  output.write_bytes(b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00")
  output.write_bytes(raw)
  output.to_bytes()
}

///|
test "null listed parts are empty but remain null in the authenticated manifest" {
  let nullable = sign_test_plain_manifest("null")
  let array = sign_test_plain_manifest("[]")
  assert_eq(@core.open_single(nullable).manifest.parts.length(), 0)
  assert_eq(document_fingerprints(nullable).parts, [])
  assert_true(
    document_fingerprints(nullable).manifest !=
    document_fingerprints(array).manifest,
  )
  let signed = append_signature(
    nullable,
    sign_cms=stub_provider,
    verify_cms=stub_provider,
  )
  assert_eq(verify_signatures(signed, verify_cms=stub_provider).length(), 1)
  let changed = encode_appended(
    parse_signature_trailer(array),
    parse_signature_trailer(signed).signatures[0],
  )
  assert_true(
    sign_test_result(() => verify_signatures(changed, verify_cms=stub_provider))
    is Err(DocumentMismatch(0)),
  )
  for invalid in ["3", "{}", "\"parts\""] {
    let doc = sign_test_plain_manifest(invalid)
    assert_true(
      sign_test_result(() => {
        append_signature(doc, sign_cms=stub_provider, verify_cms=stub_provider)
      })
      is Err(InvalidDocument),
    )
  }
}
