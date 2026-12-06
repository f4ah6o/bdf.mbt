# Repository Instructions

Read [docs/plugin-domain-notes.md](docs/plugin-domain-notes.md) for non-enforceable domain judgment rules.
All API contracts, export parity, and option/collision rules are enforced by:
`node --test plugin/test/api-surface-lint.test.mjs plugin/test/contract.test.mjs plugin/test/registry.test.mjs plugin/test/host.test.mjs`
