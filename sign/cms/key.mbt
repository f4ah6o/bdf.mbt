///|
priv enum CmsPrivateKey {
  P256Priv(Bytes)
  RsaPriv(Bytes, Bytes, Bytes, Bytes, Bytes, Bytes, Bytes)
  Ed25519Priv(Bytes)
}

///|
fn parse_p256_sec1_key(der : Bytes) -> Bytes raise CmsError {
  let root = der_parse_exact(der) catch { _ => raise InvalidPrivateKey }
  let parts = der_expect_sequence(root, 1, "ECPrivateKey") catch {
    _ => raise InvalidPrivateKey
  }
  if parts.length() < 2 {
    raise InvalidPrivateKey
  }
  let ver = der_read_small_int(parts[0]) catch {
    _ => raise InvalidPrivateKey
  }
  if ver != 1 {
    raise InvalidPrivateKey
  }
  let priv_bytes = der_read_octet_string(parts[1]).to_owned() catch {
    _ => raise InvalidPrivateKey
  }
  if priv_bytes.length() != 32 {
    raise InvalidPrivateKey
  }
  for i in 2..<parts.length() {
    if parts[i].tag == b'\xa0' {
      let inner = der_read_children(parts[i].value, 2) catch {
        _ => raise InvalidPrivateKey
      }
      if inner.length() != 1 {
        raise InvalidPrivateKey
      }
      let curve_oid = der_read_oid(inner[0]) catch {
        _ => raise InvalidPrivateKey
      }
      if curve_oid != oid_prime256v1[:] {
        raise KeyCertificateMismatch
      }
    }
  }
  priv_bytes
}

///|
fn parse_p256_private_key(
  private_key : Bytes,
  expected_pub : Bytes,
) -> Bytes raise CmsError {
  let d = if private_key.length() == 32 {
    private_key
  } else {
    let root = der_parse_exact(private_key) catch {
      _ => raise InvalidPrivateKey
    }
    let parts = der_expect_sequence(root, 1, "PrivateKey") catch {
      _ => raise InvalidPrivateKey
    }
    if parts.length() >= 3 && parts[1].tag == b'\x30' {
      let ver = der_read_small_int(parts[0]) catch {
        _ => raise InvalidPrivateKey
      }
      if ver != 0 {
        raise InvalidPrivateKey
      }
      let alg = der_expect_sequence(parts[1], 2, "PrivateKeyAlgorithm") catch {
        _ => raise InvalidPrivateKey
      }
      if alg.length() != 2 {
        raise KeyCertificateMismatch
      }
      let alg_oid = der_read_oid(alg[0]) catch {
        _ => raise InvalidPrivateKey
      }
      let curve_oid = der_read_oid(alg[1]) catch {
        _ => raise InvalidPrivateKey
      }
      if alg_oid != oid_ec_public_key[:] || curve_oid != oid_prime256v1[:] {
        raise KeyCertificateMismatch
      }
      let inner_sec1 = der_read_octet_string(parts[2]).to_owned() catch {
        _ => raise InvalidPrivateKey
      }
      parse_p256_sec1_key(inner_sec1)
    } else {
      parse_p256_sec1_key(private_key)
    }
  }
  let derived_pub = @crypto.p256_public_key(d) catch {
    _ => raise InvalidPrivateKey
  }
  if derived_pub != expected_pub {
    raise KeyCertificateMismatch
  }
  d
}

///|
fn parse_rsa_pkcs1_private_key(
  der : Bytes,
) -> (Bytes, Bytes, Bytes, Bytes, Bytes, Bytes, Bytes) raise CmsError {
  let root = der_parse_exact(der) catch { _ => raise InvalidPrivateKey }
  let parts = der_expect_sequence(root, 1, "RSAPrivateKey") catch {
    _ => raise InvalidPrivateKey
  }
  if parts.length() != 9 {
    raise InvalidPrivateKey
  }
  let ver = der_read_small_int(parts[0]) catch {
    _ => raise InvalidPrivateKey
  }
  if ver != 0 {
    raise InvalidPrivateKey
  }
  let n = der_read_nonneg_integer(parts[1]).to_owned() catch {
    _ => raise InvalidPrivateKey
  }
  let e = der_read_nonneg_integer(parts[2]).to_owned() catch {
    _ => raise InvalidPrivateKey
  }
  ignore(der_read_nonneg_integer(parts[3]) catch { _ => raise InvalidPrivateKey })
  let p = der_read_nonneg_integer(parts[4]).to_owned() catch {
    _ => raise InvalidPrivateKey
  }
  let q = der_read_nonneg_integer(parts[5]).to_owned() catch {
    _ => raise InvalidPrivateKey
  }
  let dp = der_read_nonneg_integer(parts[6]).to_owned() catch {
    _ => raise InvalidPrivateKey
  }
  let dq = der_read_nonneg_integer(parts[7]).to_owned() catch {
    _ => raise InvalidPrivateKey
  }
  let qinv = der_read_nonneg_integer(parts[8]).to_owned() catch {
    _ => raise InvalidPrivateKey
  }
  (n, e, p, q, dp, dq, qinv)
}

///|
fn parse_rsa_private_key(
  private_key : Bytes,
  expected_n : Bytes,
  expected_e : Bytes,
) -> (Bytes, Bytes, Bytes, Bytes, Bytes, Bytes, Bytes) raise CmsError {
  let root = der_parse_exact(private_key) catch { _ => raise InvalidPrivateKey }
  let parts = der_expect_sequence(root, 1, "RsaPrivateKeyInput") catch {
    _ => raise InvalidPrivateKey
  }
  let (n, e, p, q, dp, dq, qinv) = if parts.length() >= 3 &&
    parts[1].tag == b'\x30' {
    let ver = der_read_small_int(parts[0]) catch {
      _ => raise InvalidPrivateKey
    }
    if ver != 0 {
      raise InvalidPrivateKey
    }
    let alg = der_expect_sequence(parts[1], 2, "PrivateKeyAlgorithm") catch {
      _ => raise InvalidPrivateKey
    }
    if alg.length() != 2 || alg[1].tag != b'\x05' || alg[1].value.length() != 0 {
      raise KeyCertificateMismatch
    }
    let alg_oid = der_read_oid(alg[0]) catch { _ => raise InvalidPrivateKey }
    if alg_oid != oid_rsa_encryption[:] {
      raise KeyCertificateMismatch
    }
    let inner_pkcs1 = der_read_octet_string(parts[2]).to_owned() catch {
      _ => raise InvalidPrivateKey
    }
    parse_rsa_pkcs1_private_key(inner_pkcs1)
  } else {
    parse_rsa_pkcs1_private_key(private_key)
  }
  if n != expected_n || e != expected_e {
    raise KeyCertificateMismatch
  }
  if !@crypto.rsa_validate_public_key(n, e) {
    raise InvalidPrivateKey
  }
  (n, e, p, q, dp, dq, qinv)
}

///|
fn parse_ed25519_private_key(
  private_key : Bytes,
  expected_pub : Bytes,
) -> Bytes raise CmsError {
  let seed = if private_key.length() == 32 {
    private_key
  } else {
    let root = der_parse_exact(private_key) catch {
      _ => raise InvalidPrivateKey
    }
    let parts = der_expect_sequence(root, 1, "Ed25519PrivateKeyInfo") catch {
      _ => raise InvalidPrivateKey
    }
    if parts.length() < 3 || parts[1].tag != b'\x30' {
      raise InvalidPrivateKey
    }
    let ver = der_read_small_int(parts[0]) catch {
      _ => raise InvalidPrivateKey
    }
    if ver != 0 {
      raise InvalidPrivateKey
    }
    let alg = der_expect_sequence(parts[1], 2, "PrivateKeyAlgorithm") catch {
      _ => raise InvalidPrivateKey
    }
    if alg.length() != 1 {
      raise KeyCertificateMismatch
    }
    let alg_oid = der_read_oid(alg[0]) catch { _ => raise InvalidPrivateKey }
    if alg_oid != oid_ed25519[:] {
      raise KeyCertificateMismatch
    }
    let inner_bytes = der_read_octet_string(parts[2]).to_owned() catch {
      _ => raise InvalidPrivateKey
    }
    let inner_elem = der_parse_exact(inner_bytes) catch {
      _ => raise InvalidPrivateKey
    }
    let raw_seed = der_read_octet_string(inner_elem).to_owned() catch {
      _ => raise InvalidPrivateKey
    }
    if raw_seed.length() != 32 {
      raise InvalidPrivateKey
    }
    raw_seed
  }
  let derived_pub = @crypto.ed25519_public_key(seed) catch {
    _ => raise InvalidPrivateKey
  }
  if derived_pub != expected_pub {
    raise KeyCertificateMismatch
  }
  seed
}

///|
fn parse_private_key_for_cert(
  private_key : Bytes,
  cert : X509Certificate,
) -> CmsPrivateKey raise CmsError {
  match cert.public_key {
    P256(pub_key) => P256Priv(parse_p256_private_key(private_key, pub_key))
    Rsa(n, e) => {
      let (pn, pe, p, q, dp, dq, qinv) = parse_rsa_private_key(
        private_key, n, e,
      )
      RsaPriv(pn, pe, p, q, dp, dq, qinv)
    }
    Ed25519(pub_key) =>
      Ed25519Priv(parse_ed25519_private_key(private_key, pub_key))
  }
}
