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

///|
fn sign_test_fake_sealed(tag : Byte, plain_len : Int32) -> Bytes {
  let arr = Array::make(plain_len + 28, b'\x00')
  arr[0] = tag
  Bytes::from_array(arr)
}

///|
fn sign_test_encrypted_split(
  title : String,
  iter~ : Double = 1000.0,
) -> (Bytes, Array[(String, Bytes)], Bytes) raise {
  let plain = sign_test_body(title, content=Bytes::make(1200, b'z'))
  let plan = @core.prepare_sealing(plain)
  let plain_parts = plan.parts()
  let sealed_parts : Array[Bytes] = []
  for i, p in plain_parts {
    sealed_parts.push(sign_test_fake_sealed((i + 1).to_byte(), p.data.length()))
  }
  let inner = plan.inner_manifest(sealed_parts)
  let sealed_manifest = sign_test_fake_sealed(b'\x7f', inner.data.length())
  let key_slot = Json::object({
    "type": Json::string("password"),
    "kdf": Json::string("PBKDF2-SHA256"),
    "iter": Json::number(iter),
    "salt": Json::string("AAAAAAAAAAAAAAAAAAAAAA=="),
    "key": Json::string("AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=="),
  })
  let split = plan.finish(sealed_parts, inner, sealed_manifest, [key_slot])
  let part_pairs = split.parts.map(p => (p.hash, p.data))
  let map : Map[String, Bytes] = Map([])
  for p in split.parts {
    map[p.hash] = p.data
  }
  let single = @core.split_to_single(split.manifest, (hash, _) => map[hash])
  (split.manifest, part_pairs, single)
}

///|
test "encrypted single-file and split BDF sign and verify over stored bytes without keys" {
  let (enc_manifest, enc_parts, enc_single) = sign_test_encrypted_split(
    "encrypted signed doc",
  )
  let enc_header = @core.parse_header(enc_single)
  assert_eq(enc_header.flags, 1)

  let signed_enc_single = append_signature(
    enc_single,
    sign_cms=stub_provider,
    verify_cms=stub_provider,
    claims=Some(Json::object({ "role": Json::string("sealer") })),
  )
  let v_enc = verify_signatures(signed_enc_single, verify_cms=stub_provider)
  assert_eq(v_enc.length(), 1)
  assert_eq(
    v_enc[0].claims,
    Some(Json::object({ "role": Json::string("sealer") })),
  )

  // Tampering a sealed part byte inside encrypted single-file BDF causes DocumentMismatch.
  let tampered_single = signed_enc_single.to_array()
  let sig_pos = enc_single.length() - 1
  tampered_single[sig_pos] = (tampered_single[sig_pos].to_int() ^ 1).to_byte()
  assert_true(
    sign_test_result(() => {
      verify_signatures(
        Bytes::from_array(tampered_single),
        verify_cms=stub_provider,
      )
    })
    is Err(DocumentMismatch(0)),
  )

  // Tampering outer key slot metadata breaks manifest digest without needing any password.
  let enc_single2 = sign_test_encrypted_split("encrypted modified", iter=1001.0).2
  let swapped_enc = frame_single_signatures(
    enc_single2,
    extract_signatures(signed_enc_single),
  )
  assert_true(
    sign_test_result(() => {
      verify_signatures(swapped_enc, verify_cms=stub_provider)
    })
    is Err(DocumentMismatch(0)),
  )

  // Split encrypted BDF signs, appends, verifies, and transfers signatures seamlessly with single!
  let enc_map : Map[String, Bytes] = Map([])
  for pair in enc_parts {
    enc_map[pair.0] = pair.1
  }
  let enc_loader : (String, Int32) -> Bytes raise = (h, _) => enc_map[h]
  let single_sigs_json = encode_split_signatures(
    extract_signatures(signed_enc_single),
  )
  let enc_split_two = append_split_signature(
    enc_manifest,
    load_part=enc_loader,
    signatures_json=Some(single_sigs_json),
    sign_cms=stub_provider,
    verify_cms=stub_provider,
    claims=Some(Json::object({ "role": Json::string("split-auditor") })),
  )
  let split_verified = verify_split_signatures(
    enc_manifest,
    load_part=enc_loader,
    enc_split_two,
    verify_cms=stub_provider,
  )
  assert_eq(split_verified.length(), 2)
  assert_eq(
    split_verified[1].claims,
    Some(Json::object({ "role": Json::string("split-auditor") })),
  )

  // Cross-form transfer: split signatures back to encrypted single BDF verify identically!
  let enc_single_two = frame_single_signatures(
    enc_single,
    decode_split_signatures(enc_split_two),
  )
  assert_eq(verify_signatures(enc_single_two, verify_cms=stub_provider).length(), 2)
  assert_true(
    sign_test_result(() => {
      frame_single_signatures(enc_single_two, extract_signatures(enc_single_two))
    })
    is Err(InvalidTrailer),
  )

  // Tampered split encrypted part fails with DocumentMismatch.
  let bad_loader : (String, Int32) -> Bytes raise = (h, _) => {
    let orig = enc_map[h].to_array()
    orig[orig.length() - 1] = (orig[orig.length() - 1].to_int() ^ 0xff).to_byte()
    Bytes::from_array(orig)
  }
  assert_true(
    sign_test_result(() => {
      verify_split_signatures(
        enc_manifest,
        load_part=bad_loader,
        enc_split_two,
        verify_cms=stub_provider,
      )
    })
    is Err(DocumentMismatch(0)),
  )
}

///|
test "split unencrypted BDF, signatures.json codec validation, limits, and single round-trip" {
  let writer = @core.DocumentWriter::new(
    meta=Json::object({ "title": Json::string("Split BDF Doc") }),
  )
  let _ = writer.add_part("data", Bytes::make(1200, b'a'))
  let _ = writer.add_part("img", b"tiny")
  writer.add_view(
    Json::object({
      "id": Json::string("v"),
      "kind": Json::string("fixed"),
      "pages": Json::array([]),
    }),
  )
  let single = writer.write_single()
  let split = @core.single_to_split(single)
  let part_map : Map[String, Bytes] = Map([])
  for p in split.parts {
    part_map[p.hash] = p.data
  }
  let load_part : (String, Int32) -> Bytes raise = (h, _) => part_map[h]

  // Sign in single mode, verify in split mode, append 2nd sig in split mode, re-frame to single!
  let single_s1 = append_signature(
    single,
    sign_cms=stub_provider,
    verify_cms=stub_provider,
    claims=Some(Json::object({ "step": Json::number(1.0) })),
  )
  let split_sigs1 = encode_split_signatures(extract_signatures(single_s1))
  let split_sigs2 = append_split_signature(
    split.manifest,
    load_part~,
    signatures_json=Some(split_sigs1),
    sign_cms=stub_provider,
    verify_cms=stub_provider,
    claims=Some(Json::object({ "step": Json::number(2.0) })),
  )
  assert_eq(
    verify_split_signatures(
      split.manifest,
      load_part~,
      split_sigs2,
      verify_cms=stub_provider,
    ).length(),
    2,
  )
  let single_rebuilt = @core.split_to_single(split.manifest, load_part)
  let single_s2 = frame_single_signatures(
    single_rebuilt,
    decode_split_signatures(split_sigs2),
  )
  assert_eq(verify_signatures(single_s2, verify_cms=stub_provider).length(), 2)

  // 16 signatures ok, 17th rejected before invoking providers/load_part.
  let mut cur_sigs : Bytes? = None
  for _ in 0..<16 {
    cur_sigs = Some(
      append_split_signature(
        split.manifest,
        load_part~,
        signatures_json=cur_sigs,
        sign_cms=stub_provider,
        verify_cms=stub_provider,
      ),
    )
  }
  guard cur_sigs is Some(sixteen) else { fail("expected sixteen signatures") }
  assert_eq(decode_split_signatures(sixteen).length(), 16)
  let mut side_calls = 0
  let count_loader : (String, Int32) -> Bytes raise = (h, l) => {
    side_calls += 1
    load_part(h, l)
  }
  let count_prov = fn(b : Bytes) raise {
    side_calls += 1
    b
  }
  assert_true(
    sign_test_result(() => {
      append_split_signature(
        split.manifest,
        load_part=count_loader,
        signatures_json=Some(sixteen),
        sign_cms=count_prov,
        verify_cms=count_prov,
      )
    })
    is Err(LimitExceeded("signature count")),
  )
  assert_eq(side_calls, 0)

  // Malformed or unsigned signatures.json rejected before touching load_part/verify_cms.
  assert_true(
    sign_test_result(() => {
      verify_split_signatures(
        split.manifest,
        load_part=count_loader,
        b"{\"version\":1,\"signatures\":null}",
        verify_cms=count_prov,
      )
    })
    is Err(UnsignedDocument),
  )
  assert_true(
    sign_test_result(() => {
      verify_split_signatures(
        split.manifest,
        load_part=count_loader,
        b"{\"version\":1,\"signatures\":[]}",
        verify_cms=count_prov,
      )
    })
    is Err(UnsignedDocument),
  )
  for bad_json in [
    "not json",
    "[]",
    "{\"version\":2,\"signatures\":[\"AQ==\"]}",
    "{\"version\":1.0,\"signatures\":[\"AQ==\"]}",
    "{\"version\":1,\"signatures\":[\"AQ==\"],\"extra\":true}",
    "{\"version\":1,\"version\":1,\"signatures\":[\"AQ==\"]}",
    "{\"version\":1,\"signatures\":\"AQ==\"}",
    "{\"version\":1,\"signatures\":[\"not*base64\"]}",
    "{\"version\":1,\"signatures\":[\"AQ ==\"]}",
    "{\"version\":1,\"signatures\":[\"\"]}",
  ] {
    assert_true(
      sign_test_result(() => {
        verify_split_signatures(
          split.manifest,
          load_part=count_loader,
          @utf8.encode(bad_json),
          verify_cms=count_prov,
        )
      })
      is Err(InvalidTrailer),
    )
  }
  assert_eq(side_calls, 0)
  assert_true(extract_signatures(single).is_empty())
}
