# Attached CMS SignedData provider (NIST P-256 / SHA-256)

`sign/cms` implements strict ASN.1 DER parsing and encoding, X.509 P-256
certificate parsing, and attached RFC 5652 CMS `SignedData` signing and
verification using MoonBit's deterministic RFC 6979 ECDSA P-256 / SHA-256
primitives in `crypto`. It provides `p256_signer` and `p256_verifier` adapters
for [`sign/document`](../document/README.md).

## Scope and trust boundary

- **Explicit pinning & X.509 P-256 CA chain verification**:
  - `verify_p256_attached` authenticates the single `SignerInfo` against
    `trusted_certs_der` by exact DER `issuer` and `serialNumber` match. Embedded
    certificates in `SignedData.certificates` are structurally parsed but never
    implicitly trusted.
  - `sign_p256_attached_with_chain` / `p256_chain_signer` embed caller-supplied
    intermediate certificates alongside the signer certificate in
    `SignedData.certificates`.
  - `verify_p256_attached_with_ca` / `p256_ca_verifier` verify the signer
    certificate's P-256 / `ecdsa-with-SHA256` signature chain through embedded
    or caller-supplied intermediates up to explicit `trust_anchors_der`,
    enforcing X.509 `BasicConstraints` (`cA` and `pathLenConstraint`),
    `KeyUsage` (`digitalSignature`/`contentCommitment` on leaves,
    `keyCertSign` on CAs), rejection of unrecognized critical extensions, optional
    UTC validity checking (`now_unix_seconds`), and bounded chain depth
    (`max_chain_depth`).
- **Supported cryptographic profile**: NIST P-256 (`prime256v1`) ECDSA with
  SHA-256, attached `id-data` content (`version = 1`), and `IssuerAndSerialNumber`
  `SignerInfo` (`version = 1`).
- **Not included**: CRLs/OCSP revocation, ExtendedKeyUsage / name constraints /
  certificate policies, RSA/Ed25519 algorithms, detached CMS signatures, split or
  encrypted BDF containers, and RFC 3161 timestamps.
