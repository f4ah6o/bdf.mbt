# Upstream browser release attribution

The measured upstream bundle is `@bdfkit/convert-all@0.2.1` with the
matching `@bdfkit/convert@0.2.1` runtime. Author verification used the
existing Sigstore JS verifier 5.0.0 and trusted TUF roots. It validated
both SLSA v1 DSSE signatures, the GitHub issuer and publisher workflow
certificate identity, one CT proof and one Rekor proof (thresholds 1).
It separately matched each signed SHA-512 subject to the actual local
npm archive and pinned package-lock integrity; the benchmark verifies
installed Wasm and JS against these exact archives.

| Artifact | Signed tar SHA-512 |
| --- | --- |
| convert | `85b1209e0d345a50160522a77142108392fc8825b880781469f84085b4cef0bc25801c47624f372ae9a05a74598b978a9d0722341f0b9ebd9905320e150ad951` |
| convert-all | `664aee52fcb917180511aee46877ac203a785f06ff964b832c28adc0bee264c4ee2ae02e3691740a0a2e2e63feeb312851ccb4b8fc5d2faa97c3b2b17e204e34` |

Both attestations resolve source to
[`4f9af52dca60be1eb0daade39f7dc41d6a1fe431`](https://github.com/shibukawa/bdf/commit/4f9af52dca60be1eb0daade39f7dc41d6a1fe431)
at `refs/tags/v0.2.1`, the same successful
[GitHub publish run, attempt 1](https://github.com/shibukawa/bdf/actions/runs/40609234630/attempts/1).
npm registry `gitHead` and the GitHub tag agree, but are not the signature.
The exact [workflow](https://github.com/shibukawa/bdf/blob/4f9af52dca60be1eb0daade39f7dc41d6a1fe431/.github/workflows/publish.yml)
requests Go 1.27.3 and TinyGo 0.42.0. The publish
[build job](https://github.com/shibukawa/bdf/actions/runs/40609234630/job/122556391361)
actually logged Go 1.27.3 linux/amd64 and TinyGo 0.42.0 using LLVM 22.1.4.
The [build script](https://github.com/shibukawa/bdf/blob/4f9af52dca60be1eb0daade39f7dc41d6a1fe431/tools/build-npm-converters.mjs)
selects the Wasm target and upstream npm preset. No separate clang
executable/version is shown; LLVM is not relabeled as clang. This is
attribution of the measured release, not proof of a local source rebuild
or byte-identical build reproducibility.

## Recheck the signatures

With the exact releases already in the local npm cache, fetch the public
version metadata and provenance bundles into a new evidence directory;
pass the path to an already installed Sigstore JS module and a new TUF
cache directory. No registration, installation, or access to a private
repository is needed for the public metadata requests.

```sh
D=$(mktemp -d)
for p in convert convert-all; do
  curl -fsS --max-time 20 "https://registry.npmjs.org/@bdfkit%2f$p/0.2.1" > "$D/$p.json"
  curl -fsS --max-time 20 "https://registry.npmjs.org/-/npm/v1/attestations/@bdfkit%2f$p@0.2.1" > "$D/$p-attestation.json"
done
timeout 45s node compat/browser-benchmark/verify-upstream-release.mjs \
  "$D" "$SIGSTORE_MODULE_PATH" "$D/trust-cache"
```
