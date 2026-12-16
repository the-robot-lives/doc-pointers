# CHANGELOG

Dated work log — newest first. One line per landed change, extended in place as it progresses (` → develop`, ` → stage`, ` → main`).

## 2026-12-16
- feat(release): standalone zero-Mix OTP release (`DocPointers.Release`/`DocPointers.CLI`), `bin/doc-pointers-mcp` launcher, Rust CLI release-first resolution, GitHub Release workflow & `INSTALL.md` — PR #34 → develop, → stage, → main (#35/#36)

## 2026-11-30
- feat(mcp): hosted MCP deployment — delegated bearer auth, Dockerfile, vendored helm chart; fix(mcp-auth): browser-bootstrap primary, token endpoint fallback (#32) → develop → main (#33)
## 2026-10-28
- docs: add AGENT-README.md (agent orientation)

## 2026-10-26
- feat(mcp): doc-pointer/generate-batch — batch registration with verified paths, refiled on the post-#29 store pipeline and superseding #6 (#30)
- docs: correct stale "main is CI/CD-only" deploy note — merging into main triggers CI/CD (user-verified 2026-10-26)
- docs: doc-sweep 2026-10-26 — layout/arch/schema/threat-model refreshed for the Rust CLI, typed-marker grammar, and generate-batch surface; pointer registry seeded via #31
- docs: doc-sweep follow-up — PROJ-ARCH data model gains `kind`/`locations`, layout tree gains CHANGELOG + `.meta` registry, CLI.md documents the `~/.local/bin` binary, `.swift`, and per-invocation-exclude gaps (direct to develop)
