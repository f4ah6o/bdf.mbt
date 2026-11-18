# Fixed reference versus current-reader differences

The independently executed fixed Go suite has 248 cases. The current observer matches 235 and differs on 13, ignoring only human message strings. The reference is not rewritten; the filesystem runner writes full expected/actual records to observations.json separately from suite.json.

## Observer defect resolved:1
- header/encrypted-outer: original observer called core.open_single (explicitly unencrypted-only). Use existing open_encrypted_single, locked=true, read stored encrypted bytes via sealed document API. Current compiled observer returns locked=true/parts1/readsize3 exactly, no decryption or weakened core required. This was API selection, not core interoperability failure.

## Manifest default/type compatibility:6
- json/null-part: Go unmarshals null array item as zero-valued Part and empty data reads; Moon required_string expects object. Genuine strict core difference, not observation bug.
- json/opset-1: actual input {bdf:1,opset:1} has NO parts field. Failure is required_array(parts), not unsupportedopset1.
- json/whitespace: actual input whitespace+{bdf:1} lacks parts. Failure is required_array(parts), NOT rejection of JSON whitespace.
- json/part-name-uppercase: Go normalizes hex hash case and defaults missing part metadata; Moon hash validator rejects uppercase, plus input also lacks len/size/type required by Moon. Preserve as composite compatibility case, not a proof that uppercase is its only defect.
- json/short-run: input lacks parts and viewid/kind, contains irregular sheet-run arrays and null layer. Moon first rejects missingparts; downstream requiredid/kind/layer and run strictness are also differences. Cannot label solely short-run decoding issue.
- json/version-not-integer: literal JSON bdf:1.0, parts:[]; Go's int unmarshaler rejects lexical decimal representation; Moon compares numericvalue1 and accepts. This is LESS strict lexical-number compatibility, not evidence it accepts a mathematicalnoninteger1.5. Keep Go expectederror unchanged, report divergence rather than inventing a securitybug or silently normalizing JSON.

## Object strict decoding:1
- object/trailing-bytes: Go deliberately ignores bytes after bounded opstream; Moon core/object.mbt rejects remainingbytes. True strict format difference. All other synthetic object walk/decode cases match, no evidence to patch instruction observer merely to force this pass.

## Validation-stage differences:6
- part/negative-size, range-negative-length, range-negative-offset, range-offset-overflows: Go opens manifest then fails individual partread. Moon checked_size rejects negative/out-of-Int32 at manifestparse.
- part/range-past-the-end: Go opens, then readerror; Moon open_single eagerly checks available partregion and failsopen.
- part/unknown-encoding: Go opens unknownbrotli entry then readerror; Moon manifest encoding whitelist rejects duringopen.
These are not equivalent suite verdicts: expectedopenok/readerror != actualopenerror. Both ultimately deny badpartbytes, but do not count conformancePASS or rewrite golden. Int32 bounds also a documented implementation limit, not merely validationtiming.

Source anchors: core/manifest.mbt required_array/checked_size and parse_manifest_internal; core/container.mbt open_single eager ranges/unencryptedguard; core/encrypted.mbt existing encrypted adapter; core/object.mbt trailingbytes check. No other observation discrepancy found among248. This records current-reader differences, not successful cross-implementation conformance.


The follow-up [minimized policy investigation](minimal/README.md) isolates all
thirteen cases with 42 synthetic controls and records the retain decisions.
It does not remove these differences or modify the original reference score.
