# BDF document signatures

`sign/document` adds and verifies attached CMS SignedData on single-file and
split BDF documents (both unencrypted and encrypted). CMS and its trust policy
come from an explicit application provider; this package does not manage
signing keys, parse X.509, or ship a default signer or verifier.

- `append_signature(input, sign_cms~, verify_cms~, claims~)` calls the
  signer with canonical BDF payload bytes. It keeps every original BDF byte
  and existing DER record, verifies the earlier signatures and the exact
  payload in the returned DER, then writes the appended BDF.
- `verify_signatures(input, verify_cms~)` requires at least one signature
  and returns claims, indexes, and DER fingerprints only if all signatures match.
  It never returns a partially successful chain.
- `append_split_signature(manifest_json, load_part~, signatures_json~, sign_cms~, verify_cms~, claims~)`
  and `verify_split_signatures(manifest_json, load_part~, signatures_json, verify_cms~)`
  operate on upstream `signatures.json` envelopes alongside `manifest.json` and
  stored part bytes (`parts/<hash>`).
- `extract_signatures(input)`, `frame_single_signatures(single_bdf, signatures)`,
  `decode_split_signatures(signatures_json)`, and `encode_split_signatures(signatures)`
  transfer raw CMS DER records losslessly between single-file `bdfs` v1 trailers
  and split `signatures.json` envelopes without re-signing.
- `sign_cms` and `verify_cms` are synchronous required callbacks returning
  bytes or raising. The signer returns attached CMS SignedData. The verifier
  must cryptographically validate the attached id-data, have one signer,
  apply the application's algorithms, signer and certificate policies, and
  return **exactly** the authenticated embedded content. It must raise if
  it cannot do so. A callback that merely extracts the payload, accepts an
  unverified signature, or relies on untrusted claims is not a verifier.

The library validates the BDF data the provider has authenticated, not
whether the provider is trustworthy. Success says neither that certificates
have been trusted by this library nor that the signer is who a claim names.
The host must make those decisions. This package does not ask the browser
to sign and does not vend a WebCrypto CMS implementation. A caller that
already has an appropriate synchronous CMS provider can use the MoonBit API
on JS, Wasm GC, or native. The Node/OpenSSL sample below uses an isolated,
test-only host provider, not a default application configuration.

## What is covered

The format follows pinned upstream BDF signature v1 across single-file and split
containers (`manifest.json` + stored parts + `signatures.json`) for both
unencrypted (`flags = 0`) and encrypted (`flags = 1` / split `encryption`)
documents without requiring decryption keys or passwords: canonical stored outer
manifest JSON excluding the top-level `off` field of each listed part, SHA-256 of
each stored part's bytes in order, and SHA-256 of each earlier CMS record in
order. Part offsets, padding outside the listed parts, certificate identity and
signing time outside authenticated provider policy are not independently
attested. A valid earlier prefix remains valid: removing a final suffix of
signatures can leave an older valid document, while removing an earlier
signature from a still-present later record breaks its previous-record check.
If a particular number, latest DER fingerprint, or signer sequence matters, track
and enforce that expectation outside the document. Removing every signature
returns UnsignedDocument, not success. A document opened for viewing without this
verification must not be assumed signed.

The package accepts single-file (identity or standard raw-DEFLATE manifest) and
split BDF inputs under these caps:

| Item | Limit |
| --- | ---: |
| Input and appended file | 64 MiB |
| Stored, expanded, and canonical manifest | 1 MiB each |
| Manifest parts | 4,096 |
| Signatures in a file | 16 |
| One DER record; signature block | 1 MiB; 8 MiB |
| Split `signatures.json` | 12 MiB |
| Base64-encoded split CMS DER | 1,398,104 chars |
| Authenticated or generated JSON payload | 1 MiB |
| Canonical claims | 64 KiB |
| JSON container depth | 128 |

Trailing data in the compressed manifest member, duplicate JSON keys
and duplicate part hashes, overlapping nonempty stored part spans, malformed
framing or unsupported versions fail closed. Stored part bytes are hashed
without expanding or decrypting them. Split signatures follow upstream
`signatures.json` (`{"version":1,"signatures":[...]}`). Timestamp authority
(RFC 3161) verification and CMS cryptographic validation are handled by caller
providers (such as [`sign/cms`](../cms/README.md)). Treat test keys and any
private application keys as separate concerns; the package accepts and returns
only CMS bytes.

## Reproduce the real interoperability checks

Use the fixed upstream Go checkout at
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`,
its public `testdata/demo.bdf`, a trusted installed OpenSSL and Node, and
the repository's Moon SDK. Do not pass real keys or private documents.

```sh
PRODUCT_ROOT="$PWD"
(
  cd "$PINNED_GO_CHECKOUT"
  test "$(git rev-parse HEAD)" = a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22
  GOPROXY=off GOTOOLCHAIN=local go build -p 2 -o "$ORACLE" "$PRODUCT_ROOT/compat/sign_document/oracle.go"
)
moon build -j 2 --target js compat/sign_document
node compat/sign_document/verify.mjs "$ORACLE" "$PINNED_GO_CHECKOUT/testdata/demo.bdf" "$NEW_OUTPUT"
```

The harness generates and removes its own temporary synthetic RSA keys,
uses only the synthetic certificate and no OS root store, and tests both
directions: Go signatures verified through MoonBit and OpenSSL, and
MoonBit/OpenSSL signatures verified by Go. It runs the pinned demo,
a synthetic BDF with identity and compressed stored parts, and the
distinct empty manifests: MoonBit `parts:[]`, and `parts:null` produced by
marshalling the pinned Go Manifest type with a nil Parts slice (the
higher-level Go document writer normally uses an empty array). It checks one/two records, exact embedded canonical payloads,
the preserved body and previous DER, a known valid prefix, document changes,
misordered/missing earlier records, unsigned input, provider refusal and a
different synthetic signing certificate. Retained output files contain no
private keys.
