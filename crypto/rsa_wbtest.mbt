///|
fn rsa_test_hex(hex : String) -> Bytes {
  let chars = hex.to_array()
  let out : Array[Byte] = []
  let nibble = (c : Char) => {
    let code = c.to_int()
    if code >= 48 && code <= 57 {
      code - 48
    } else if code >= 97 && code <= 102 {
      code - 87
    } else if code >= 65 && code <= 70 {
      code - 55
    } else {
      abort("invalid hex")
    }
  }
  for i = 0; i + 1 < chars.length(); i = i + 2 {
    out.push(((nibble(chars[i]) << 4) | nibble(chars[i + 1])).to_byte())
  }
  Bytes::from_array(out)
}

///|
test "RSASSA-PKCS1-v1_5 SHA-256 OpenSSL 2048-bit round-trip and CRT match" {
  let n = rsa_test_hex(
    "a8b29cbef30a2a214f00fbd40a7d7d7cfbc30b018fcd0a665ff5673b1776acb714b856531ca426b09c73d7d7b38249df6f94210cdf03958d3d61d375fd793304a74ce08715de8be60bf1bcc4b65af5a35dd12cd59c2556c224001a2b3c3501118e7092e3fbd82224a10df0a992ed0c644a8247fe7a77b439096b7fc33ffe5eaad82cb21e4d405ac20c5ed52ada9f424ce21e70a0e4256b964846ea4e307434cd82f53bd6f3c4eb1a725595c2de9411ddfe7bda7de7fff6bfb679c067b37efe7e0f20102ccabc0dc346734319f08cc8171a7e939fb2d921fc53b9e82a1ab23277d2c78f47d94944d88014c48f7db8d725957beacc47c344a335485062e800f7b3",
  )
  let e = rsa_test_hex("010001")
  let d = rsa_test_hex(
    "0b4ed5b4f303a6694f2b68b600f2027c633fe2b7fb14aa72cc51ddd6972f0c4ac567c9d98e5cee7efe2dc1b522c24403672e4dbcd8221c5f38531b6298580c746e6677d27643d1aadcf81a4831550d8c22d8c7a195f2e6cae2b0e3102cdbfcb35991f036ba05f5dbf0b3c78306673f6265a030053dde5245547d51361c4f07b75e0cd0c9284463c48c792e40f71083150a4de1bde74c29f30d8afefacc547be35100dbae3f609c5a203358d894cc16678f07014436794b0fbe4e9f91353849b40801f6b761cc705ba1828ff4e8e7288fc29a55ff7ac16f4317d37dfab77f1248b42d2285e9d01b3fb43271871533732b8c1d1f7494b6d26ae89f1afb8325b381",
  )
  let p = rsa_test_hex(
    "e140d5a1c19ab67c608c257e240cee10fca4cf82626ed435e736fd8a2c24ad35abbdd7f90daa9cd449e308d667f210de2a78904c8c5bbeea5237526553ff5bab2f83d37e05b285eab164fdd232377fb65f49e595858517fd7498eca365fc30e8473ca1d17807ca42d9ea88c4e65eea30c34a4d8ab53acaf2415dba741e1161c1",
  )
  let q = rsa_test_hex(
    "bfb9858ae0c11642be4fd14a62afceb1e139c1ff9e704c3f7bceaf6a23b4460bc14b83631c6c41692616c3f0637ad4e7f7fe60ac90c223d7e03f0e9fab1c2a77dd922bf010bf0bf34798febd952ff5bfd3625501ccc5bb4b52984825206a253ce28e5334f9ef13377392f80bb31dff6df50faa53af96afc9226b29907e398e73",
  )
  let dp = rsa_test_hex(
    "705c39f46531ba839259763e54d74a4d98e8d145f5b9d90b4659ace126a1e8f0d3c9701920d31145e7d16350282b9c7465f51bedc339e4a2d7fe1690caf49f12663238e62d0b5f37b1e371a54f3d55ec6fddd9b2db1687dffb3069221cb64ee31eddc4ce4b347f951744a192ae637c2874d1f49a134acf7f4651edb70c649941",
  )
  let dq = rsa_test_hex(
    "2deeaf7cbf2de33c6845cd196a1d3e82c537c62f8c70d103a090badbcde401a80d4e1f131e9b1ceca910692eed565f2d97ef5c8fdb3a77c5df569c154ab43bc46dd3f82cd28642c1ad148d6b3413c2678ba8123f952486239c8d1933b3d95a4484ee9e26a1fe51f745fc1eeb06a5982d6ab9af0fcf90655ae5a110db2a3275db",
  )
  let qinv = rsa_test_hex(
    "b3cc5f726297bcafe9dfa323c05a1bc0904f94dcd140e89d9f1163520e545c1bc84b6a521487f1b31b2b3a0a1ae958c837fc6d7a0d70b3d33ad6d9160371e525e4ab3165080cd32bf01cb8ec989e820bf857ebf34c5d27e302932c2b03ad210bdb741e5f4e80539109ecf1424372bad35712848b88dbd522458e0cebc1bd652d",
  )
  let openssl_sig = rsa_test_hex(
    "97c21c28b0e591f33980a558b4127c1e4b81cad5e6ba0ba504dd5b69411069d85c49b3d2d4eb13588031d49b9357f2914018428f6b92dd19390fda1d80291c281257a1c557d4c0c087784f0d8fdd65741f973ca8e6ea60eafe071890a18b01d772a60d38ed40a2d5d9eec6f4fe4027ca314f1536c2c5aaeba8f853f930f2e507416e288b211b6a30f0d6d29be34ac71f17a3994fa6643bd173e127c189b398839cab55b6df9ba72e764bfc345be790decf3bc132551d5fdf03567af1803ca2ba0e6fd9cc1bcff2c9766baad418207e0de3a1c1df7a546ad93aed687e5a5c0da9ee772360d5f95965209a452b3769b297e85f88fa7c9b49902405d95351f98539",
  )

  assert_true(rsa_validate_public_key(n, e))
  let msg = b"hello rsa pkcs1v15"
  assert_true(rsa_pkcs1v15_sha256_verify(n, e, msg, openssl_sig))

  let sig_d = rsa_pkcs1v15_sha256_sign(n, d, msg)
  let sig_crt = rsa_pkcs1v15_sha256_sign_crt(n, e, p, q, dp, dq, qinv, msg)
  assert_eq(sig_d, openssl_sig)
  assert_eq(sig_crt, openssl_sig)
  assert_false(rsa_pkcs1v15_sha256_verify(n, e, b"hello rsa pkcs1v16", sig_crt))

  let bad_sig = sig_crt.to_array()
  bad_sig[0] = (bad_sig[0].to_int() ^ 1).to_byte()
  assert_false(
    rsa_pkcs1v15_sha256_verify(n, e, msg, Bytes::from_array(bad_sig)),
  )
  assert_false(rsa_pkcs1v15_sha256_verify(n, e, msg, sig_crt[:255].to_owned()))
  assert_false(rsa_pkcs1v15_sha256_verify(n, e, msg, n))

  // Modulus and exponent bounds + CRT self-check enforcement.
  let too_small = Bytes::make(128, b'\xff')
  assert_false(rsa_validate_public_key(too_small, e))
  let even_n = n.to_array()
  even_n[even_n.length() - 1] = (even_n[even_n.length() - 1].to_int() & 0xfe).to_byte()
  assert_false(rsa_validate_public_key(Bytes::from_array(even_n), e))
  assert_false(rsa_validate_public_key(n, b"\x01"))
  assert_false(rsa_validate_public_key(n, b"\x02"))

  let bad_dp = dp.to_array()
  bad_dp[bad_dp.length() - 1] = (bad_dp[bad_dp.length() - 1].to_int() ^ 1).to_byte()
  let crt_err = try {
    ignore(
      rsa_pkcs1v15_sha256_sign_crt(
        n,
        e,
        p,
        q,
        Bytes::from_array(bad_dp),
        dq,
        qinv,
        msg,
      ),
    )
    false
  } catch {
    InvalidKeyWrap => true
    _ => false
  }
  assert_true(crt_err)
}
