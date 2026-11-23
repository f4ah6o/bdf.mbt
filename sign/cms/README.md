# Attached CMS SignedData provider (P-256, RSA-SHA256, Ed25519)

`sign/cms` implements strict ASN.1 DER parsing and encoding, X.509 certificate
and CRL parsing, and attached RFC 5652 CMS `SignedData` signing and
verification using MoonBit's deterministic RFC 6979 ECDSA P-256 / SHA-256,
RSASSA-PKCS1-v1_5 SHA-256 (2048–4096 bit), and RFC 8032 Ed25519 / SHA-512
primitives in `crypto`. It provides `cms_signer`, `cms_verifier`,
`cms_ca_verifier`, and legacy `p256_*` adapters for
[`sign/document`](../document/README.md).

## Scope and trust boundary

- **Explicit pinning & X.509 CA chain verification**:
  - `verify_attached` / `verify_p256_attached` authenticate the single
    `SignerInfo` against `trusted_certs_der` by exact DER `issuer` and
    `serialNumber` match. Embedded certificates in `SignedData.certificates` are
    structurally parsed but never implicitly trusted.
  - `sign_attached` / `sign_p256_attached_with_chain` / `cms_signer` /
    `p256_chain_signer` embed caller-supplied intermediate certificates alongside
    the signer certificate in `SignedData.certificates`.
  - `verify_attached_with_ca` / `verify_p256_attached_with_ca` /
    `cms_ca_verifier` / `p256_ca_verifier` verify the signer certificate's
    signature chain (P-256, RSA-SHA256, Ed25519, including mixed-algorithm chains)
    through embedded or caller-supplied intermediates up to explicit
    `trust_anchors_der`, enforcing X.509 `BasicConstraints` (`cA` and
    `pathLenConstraint`), `KeyUsage` (`digitalSignature`/`contentCommitment` on
    leaves, `keyCertSign` on CAs, `cRLSign` when verifying CRLs), X.509 v3
    `ExtendedKeyUsage` chain intersection (`required_eku_oids`, with absent EKU
    unconstrained per RFC 5280 §4.2.1.12 and `anyExtendedKeyUsage` honored;
    `oid_eku_ocsp_signing` exported for delegated OCSP responders), X.509
    v1/v2 CRL revocation checking across caller `crls_der` and embedded
    `SignedData.crls` (`require_crl` fail-closed option; rejects delta CRLs,
    `issuingDistributionPoint`, and indirect `certificateIssuer` CRLs),
    RFC 6960 `BasicOCSPResponse` revocation checking across caller
    `ocsp_responses_der` and CMS v5 `[1] OtherRevocationInfoFormat`
    (`id-ri-ocsp-response` / `id-pkix-ocsp-basic`, SHA-1/SHA-256 `CertID`,
    `byName`/`byKey` responders, direct CA or `id-kp-OCSPSigning` delegated
    responders with `id-pkix-ocsp-nocheck` or CRL fallback, `require_ocsp`,
    `require_revocation` for combined CRL/OCSP coverage, and
    `max_ocsp_age_seconds` to bound `thisUpdate` freshness and require bounded
    age when `nextUpdate` is omitted), rejection of unrecognized critical
    extensions, optional UTC validity checking (`now_unix_seconds`; required
    whenever `require_crl`, `require_ocsp`, `require_revocation`, or
    `max_ocsp_age_seconds` is enabled), and bounded chain depth
    (`max_chain_depth`).
  - **RFC 3161 / RFC 5816 Timestamp Authorities (TSA)**:
    `build_timestamp_request`, `build_signature_timestamp_request`,
    `extract_timestamp_token`, `verify_timestamp_token`,
    `verify_timestamp_response`, `attach_signature_timestamp`, and
    `verify_signature_timestamp` (plus integrated `tsa_trust_anchors_der`,
    `require_timestamp`, and `tsa_expected_policy_oid` options on
    `verify_attached_with_ca` / `verify_p256_attached_with_ca` /
    `cms_ca_verifier` / `p256_ca_verifier`). Enforces strict `TSTInfo` DER
    (whole-second and fractional UTC `GeneralizedTime`, with exact-second
    `now_unix_seconds` `.000000000Z` future comparison), required
    `SigningCertificate` / `SigningCertificateV2` (`ESSCertID` /
    `ESSCertIDv2`), critical exclusive `id-kp-timeStamping` EKU per RFC 3161
    §2.3, `TSTInfo.tsa` `directoryName` / `subjectAltName` (`dNSName`,
    `rfc822Name`, `URI`, `iPAddress`, `directoryName`) matching with
    fail-closed rejection for unsupported `GeneralName` choices, RFC 3161 §2.2
    request-binding (`expected_hash_alg_oid` / `request_der`), RFC 3161 §3.3
    historical verification (accepting multi-token
    `id-aa-signatureTimeStampToken` sets when at least one verified timestamp
    proves the signature existed while the signer certificate and CA chain were
    valid, evaluating TSA/signer CA chains at `genTime` and CRL/OCSP revocation
    freshness at `now_unix_seconds`, and returning the earliest qualifying
    timestamp in `verify_signature_timestamp`), full CA + CRL/OCSP revocation verification (including CMS v5 embedded
    OCSP), and opt-in SHA-1 imprint tolerance (`allow_sha1_imprint`).
- **Supported cryptographic profile**:
  - NIST P-256 (`prime256v1`) ECDSA with SHA-256 (raw scalar, SEC1, PKCS#8 keys)
  - RSASSA-PKCS1-v1_5 SHA-256 with 2048–4096-bit RSA keys (PKCS#1, PKCS#8 keys)
  - Pure Ed25519 with SHA-512 per RFC 8410 / RFC 8419 (raw seed, PKCS#8 keys)
  - Attached `id-data` content (`SignedData` `version = 1`, or `version = 5`
    when `[1] crls` carries `OtherRevocationInfoFormat`) and
    `IssuerAndSerialNumber` `SignerInfo` (`version = 1`), plus RFC 3161
    `id-ct-TSTInfo` `TimeStampToken` (`SignedData` `version = 3` or `5`) and
    `id-aa-signatureTimeStampToken` unsigned attributes.
- **Not included**: OCSP/TSA HTTP networking fetchers, RSA-PSS, name
  constraints / certificate policies, delta/indirect/partitioned CRLs, and
  detached CMS signatures. Combined with [`sign/document`](../document/README.md),
  supports single-file and split BDF containers across unencrypted and
  encrypted (password / ECDH) documents with bidirectional upstream Go
  (`shibukawa/bdf`) interoperability.
