# CHANGELOG

Dated work log — newest first. One line per landed change, extended in place as it progresses (` → develop`, ` → stage`, ` → main`).

## 2026-11-11
- fix(cli): prebuilt backend — the Rust CLI runs a `MIX_ENV=prod` escript built once per source fingerprint (`_build/cli/rel/<fp>/`), under an exclusive lock with temp-dir + rename publish, instead of `mix doc_pointers.cli` (which compiled in the shared dev `_build` on every call and raced, e.g. `:idna` rebar3 failures). `doc-pointers backend status|build [--force]`; `DOC_POINTERS_BACKEND=mix` restores the old path
- feat(mcp): multi-root — `--allow-root PATH` (repeatable) / `DOC_POINTERS_ALLOWED_ROOTS`; tools take an optional absolute `root`, and absolute `file_path`/`location`/`file_prefix` route to the owning git project's own Store
- fix(store): a gitlink dir populated without a `.git` entry (manual copy / uninitialized submodule with files) owns its files as its own store instead of leaking them into the parent's

## 2026-10-28
- docs: add AGENT-README.md (agent orientation)

## 2026-10-26
- feat(mcp): doc-pointer/generate-batch — batch registration with verified paths, refiled on the post-#29 store pipeline and superseding #6 (#30)
- docs: correct stale "main is CI/CD-only" deploy note — merging into main triggers CI/CD (user-verified 2026-10-26)
- docs: doc-sweep 2026-10-26 — layout/arch/schema/threat-model refreshed for the Rust CLI, typed-marker grammar, and generate-batch surface; pointer registry seeded via #31
- docs: doc-sweep follow-up — PROJ-ARCH data model gains `kind`/`locations`, layout tree gains CHANGELOG + `.meta` registry, CLI.md documents the `~/.local/bin` binary, `.swift`, and per-invocation-exclude gaps (direct to develop)
