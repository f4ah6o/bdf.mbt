///|
async test "host sealer preserves the requested segment and uses the supplied recipient" {
  let input = segment_upstream_bytes(SEGMENT_UPSTREAM_INPUT)
  let private_key = Bytes::make(32, b'\x11')
  let public_key = @crypto.p256_public_key(private_key)
  let ephemeral = Bytes::make(32, b'\x22')
  let content_key = Bytes::make(32, b'\x33')
  let held : Array[@core.Segment] = [{ view: "pages", from: 0, to: 3, }]
  let expected = write_unsealed(
    input,
    { view: "pages", from: 3, to: 6, },
    have=held,
  )
  let sealed = seal_ecdh(
    input,
    public_key,
    4,
    recipient => {
      assert_eq(recipient, public_key)
      let epk = @crypto.p256_public_key(ephemeral)
      let shared = @crypto.p256_ecdh(ephemeral, recipient)
      let salt = @crypto.sha256_bytes(epk + recipient)
      let kek = @crypto.hkdf_sha256(shared, salt, b"bdf ecdh v1", 32)
      let wrapped = @crypto.aes_key_wrap(kek, content_key)
      let mut counter = 0
      {
        key_slot: Json::object({
          "type": Json::string("ecdh"),
          "crv": Json::string("P-256"),
          "kdf": Json::string("HKDF-SHA256"),
          "epk": Json::string(@base64.encode(epk[:])),
          "key": Json::string(@base64.encode(wrapped[:])),
        }),
        seal: (data, hash) => {
          counter += 1
          let nonce = Bytes::make(12, counter.to_byte())
          let aad = if hash == "manifest" {
            b"manifest"
          } else {
            @hex.decode(hash[:])
          }
          let (ciphertext, tag) = @crypto.aes_gcm_encrypt(
            content_key, nonce, data, aad,
          )
          nonce + ciphertext + tag
        },
      }
    },
    pages=3,
    have=held,
  )
  let opened = @core.open_encrypted_with_ecdh(sealed, private_key)
  let expected = @core.open_single(expected)
  assert_eq(opened.manifest.parts.length(), expected.manifest.parts.length())
  for index, part in opened.manifest.parts {
    assert_eq(part.hash, expected.manifest.parts[index].hash)
    assert_eq(opened.part(part.hash), expected.part(part.hash))
  }
  for index, page in opened.manifest.views[0].pages {
    assert_eq(
      page.layers.length(),
      expected.manifest.views[0].pages[index].layers.length(),
    )
    if page.layers.get(0) is Some(layer) {
      assert_eq(
        layer.object,
        expected.manifest.views[0].pages[index].layers[0].object,
      )
    }
  }
}
