# bdf.mbt Documentation

Central index of technical guides, API references, verification/release procedures, and historical records in `docs/`.

For a high-level project overview, see the [repository README](../README.md).
For npm package consumers (prebuilt ES modules, Workers, forms, PDF export, and JS/Wasm GC bridges), see the [library package README](../plugin/library/README.md).
For the Japanese demo site and its documentation pages, see [site/README.md](../site/README.md).

## Guides & API reference

| Document | Summary |
| --- | --- |
| [browser.md](browser.md) | Browser Canvas mounting, Worker-backed viewer, converter Worker, region rendering, split/encrypted BDF, interactive search/selection, progressive previews, audio/MIDI, and PNG thumbnails |
| [format-plugin-api.md](format-plugin-api.md) | Versioned JavaScript file-format plugin API (v1): registry, host, worker installer, descriptor/options/result contracts, and trust model |
| [diagram-plugins.md](diagram-plugins.md) | Excalidraw and Mermaid diagram plugins and the shared `encodeDiagram` / `encodeDiagramDocument` encoder |
| [plugin-domain-notes.md](plugin-domain-notes.md) | Concise domain-specific judgment notes for format plugin implementations |
| [font-files.md](font-files.md) | Passing caller-supplied font bytes (`options.fontFiles`) into the native converter Worker |
| [local-fonts-ui.md](local-fonts-ui.md) | Viewer Local Font Access UI (`site/assets/local-fonts.js`), desktop setup, and output limitations |
| [cli.md](cli.md) | Experimental read-only linear-wasm BDF CLI (`cmd/bdf`) build, moonrun policy, and safety boundaries |

## Architecture & contracts

| Document | Summary |
| --- | --- |
| [p0-conversion-contract.md](p0-conversion-contract.md) | P0 conversion entrypoint contract for the bytes API and PDF bridge |
| [text-baseline-contract.md](text-baseline-contract.md) | Text baseline rendering and selection contract investigation (Japanese) |
| [markdown-image-order.md](markdown-image-order.md) | Markdown export figure ordering and provenance API |
| [wasm-size.md](wasm-size.md) | Wasm GC and JavaScript payload size comparison against upstream `@bdfkit` presets |

## Release, status & verification

| Document | Summary |
| --- | --- |
| [npm-release.md](npm-release.md) | `bdf.mbt` npm CalVer release process, Trusted Publishing (OIDC), and local tarball preparation |
| [verification-scope.md](verification-scope.md) | Retained vs. dropped formats, local `actrun` verification gates, PR-scoped acceptance, and manual deployment boundaries |
| [port-status.md](port-status.md) | Porting status across converters, forms, print, and site, plus documented format gaps |
| [parity.md](parity.md) | Document parity differential harness against upstream `@bdfkit/convert-all` and baseline differences |
| [roadmap.md](roadmap.md) | Upstream porting roadmap, milestones, targets, risks, and tracked issue index |
| [moon-warnings.md](moon-warnings.md) | MoonBit compiler warning baseline (`moon-warning-baseline-js.json`, `moon-warning-baseline-wasm-gc.json`) |

## Historical audits, triages & pilots

These documents record point-in-time investigations, measurements, and triage dispositions and are kept for provenance:

| Document | Summary |
| --- | --- |
| [upstream-porting-plan.md](upstream-porting-plan.md) | 2026-11-12 feature-by-feature gap audit against upstream `shibukawa/bdf` |
| [issue-triage-20261122.md](issue-triage-20261122.md) | Issue triage disposition (2026-11-22) |
| [issue-triage-20261113.md](issue-triage-20261113.md) | Local issue triage disposition (2026-11-13) |
| [compatibility-feedback.md](compatibility-feedback.md) | External compatibility feedback tracking note |
| [parity-text-justification.md](parity-text-justification.md) | DOCX text justification parity slice analysis |
| [turtles-pilot.md](turtles-pilot.md) | Mutation-testing pilot plan for `core/bytes.mbt` using `turtles` |
| [turtles-pilot-results.md](turtles-pilot-results.md) | Recorded results of the `core/bytes.mbt` mutation-testing pilot |
| [xlsx-fixture-storage.md](xlsx-fixture-storage.md) | Historical XLSX fixture storage measurements and migration notes |
| [research/bdf-cli-moonx-20261117.md](research/bdf-cli-moonx-20261117.md) | Research notes for the `cmd/bdf` linear-wasm CLI probe |
