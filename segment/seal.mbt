///|
/// A fresh ECDH key slot and the host's AES-GCM sealing operation. The
/// callback receives the stored bytes and their lowercase hex hash, or
/// "manifest". It returns a 12-byte nonce, ciphertext and a 16-byte tag.
pub(all) struct EcdhSealer {
  key_slot : Json
  seal : async (Bytes, String) -> Bytes
}

///|
/// Build a single-file segment for the request's 65-byte uncompressed
/// P-256 public key. The host authorizes requests and uses its platform
/// crypto provider to validate the recipient point and create a fresh sealer.
pub async fn seal_ecdh(
  data : Bytes,
  public_key : Bytes,
  page : Int32,
  new_sealer : async (Bytes) -> EcdhSealer,
  view~ : String = "",
  pages~ : Int32 = DEFAULT_PAGES,
  have~ : Array[@core.Segment] = [],
) -> Bytes {
  if public_key.length() != 65 || public_key[0] != b'\x04' {
    raise InvalidRequest("invalid P-256 public key")
  }
  let doc = @core.open_single(data)
  let range = plan(doc.manifest, page, view~, pages~, have~)
  let sealer = new_sealer(public_key)
  guard sealer.key_slot is { "type": String("ecdh"), .. } else {
    raise InvalidRequest("expected an ECDH key slot")
  }
  let plain = write_unsealed(data, range, have~)
  @core.prepare_sealing(plain).seal_single([sealer.key_slot], sealer.seal)
}
