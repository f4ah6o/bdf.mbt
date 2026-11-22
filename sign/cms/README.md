# Attached CMS SignedData provider (NIST P-256 / SHA-256)

`sign/cms` implements strict ASN.1 DER parsing and encoding, X.509 P-256
certificate parsing, and attached RFC 5652 CMS `SignedData` signing and
verification using MoonBit's deterministic RFC 6979 ECDSA P-256 / SHA-256
primitives in `crypto`. It provides `p256_signer` and `p256_verifier` adapters
for [`sign/document`](../document/README.md).

## Scope and trust boundary

- **Explicit certificate pinning only**: `verify_p256_attached` authenticates
  the single `SignerInfo` against the caller-supplied `trusted_certs_der` list
  by exact DER `issuer` and `serialNumber` match. Any embedded certificates in
  `SignedData.certificates` are structurally parsed but never trusted.
- **Supported cryptographic profile**: NIST P-256 (`prime256v1`) ECDSA with
  SHA-256, attached `id-data` content (`version = 1`), and `IssuerAndSerialNumber`
  `SignerInfo` (`version = 1`).
- **Not included**: X.509 chain/CA path validation, certificate expiry checks,
  CRLs/OCSP revocation, key-usage/EKU policy, RSA/Ed25519 algorithms, detached
  CMS signatures, and RFC 3161 timestamps.
