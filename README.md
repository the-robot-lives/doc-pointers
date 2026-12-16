# doc-pointers

<!-- 〚📁:d1c33f00-f644-59c5-a356-5250e5ce1288〛 Doc Pointers Overview :: Repo entry point: what doc-pointers is, marker grammar, install, and MCP setup. -->

**Repo:** https://github.com/the-robot-lives/doc-pointers

Mint durable, code-stable citations for a source locus with a **UUIDv5** identity. Source markers use `〚🔧:550e8400-e29b-51d4-a716-446655440000〛`; existing 4-glyph hieroglyph tokens remain lookup aliases.

## What

An Elixir (`~> 1.18`) Mix app (`:doc_pointers`) with two surfaces sharing one store:

- **MCP** — stdio (preferred) or loopback Streamable HTTP, so agents can resolve pointers.
- **Library** — `DocPointers.generate/3,4` for Elixir callers.
- **CLI** — Rust `doc-pointers` scans markers and Markdown, using the Elixir store as its persistence backend. See [CLI guide](docs/CLI.md).

Default MCP tools are read-only (`doc-pointer/lookup`, `doc-pointer/list`); `generate`/`update` stay off unless you pass `--write` or `confirm=true`.

## Why

Docs that cite `file:line` go stale the moment code moves. A doc-pointer is an identity for a *locus* that survives refactors — the token resolves to the code wherever it lives now. Part of the Noizu NPL dev-tooling MCP family (the same review/memory surfaces that consume doc-pointers).

## Marker grammar

An opening marker is `〚{emoji}:{lowercase UUIDv5}〛`. `📁` means file, `📦` means module/class/struct, `🔌` means interface/protocol/behavior contract, `🧩` means a cross-cutting component, `🔧` means function, `🔀` means logic region, and `📐` means a Mermaid or PlantUML diagram. An opening marker may be followed by `Name :: Description`.

Components, logic regions, and diagrams can close with `〚/{same emoji}:{same UUID}〛`. The closing type and UUID must match the opening marker. A component UUID can recur in multiple noncontiguous spans, including different files; the store keeps one identity and a `locations` array of source spans (`file_path`, optional `line` and `end_line`). Other kinds have one anchor. Nested or overlapping components are valid.

The legacy `⟦four glyphs⟧` form remains readable for existing citations; new markers use the typed UUID form. New deep links may use `?pointer=UUID`; existing `?code=⟦TOKEN⟧` links remain valid for consumers that support them.

## Stored kinds

Source markers always carry the scope emoji, but `.meta/pointers.yaml` stores `kind` as a canonical **string** so fine-grained types are differentiated:

| String kind | Marker emoji |
|---|---|
| `file` | 📁 |
| `module` (default), `class`, `struct` | 📦 |
| `interface` (default), `protocol`, `behaviour` | 🔌 |
| `function` (default) | 🔧 |
| `logic` | 🔀 |
| `component` | 🧩 |
| `diagram` | 📐 |

Emoji markers normalize to the emoji's canonical default string when stored (`📦` → `module`, `🔌` → `interface`); fine-grained kinds are set explicitly via the tools' `kind` argument. Tools accept both string kinds and legacy emoji, normalizing emoji to strings. Existing yamls with emoji kinds keep loading — the kind normalizes on load and is written back as a string on the next store save.

`doc-pointer/lookup` accepts a plain UUID, `emoji:UUID`, a full typed marker, or a legacy glyph marker. It returns metadata and bounded source snippets. A component lookup returns one snippet for each stored occurrence; missing files appear as a per-occurrence error.

## Quick Install (Standalone — No Elixir or Rust Required)

Download the prebuilt standalone archive (`doc-pointers-darwin-arm64.tar.gz` or `doc-pointers-linux-amd64.tar.gz`) from [GitHub Releases](https://github.com/the-robot-lives/doc-pointers/releases/latest), bundling the Rust CLI, self-contained OTP release, and `doc-pointers-mcp` launcher:

```sh
sh -eu -c '
  [ -n "${HOME:-}" ] || { echo "HOME is not set" >&2; exit 1; }
  OS="$(uname -s | tr "[:upper:]" "[:lower:]")"
  ARCH="$(uname -m)"
  case "$ARCH" in
    x86_64)        ARCH="amd64" ;;
    arm64|aarch64) ARCH="arm64" ;;
    *) echo "Unsupported arch: $ARCH (build from source with: make standalone-package)" >&2; exit 1 ;;
  esac
  case "${OS}-${ARCH}" in
    darwin-arm64|linux-amd64) ;;
    *) echo "No prebuilt archive for ${OS}-${ARCH}; build from source with: make standalone-package" >&2; exit 1 ;;
  esac
  PKG="doc-pointers-${OS}-${ARCH}"
  BASE="https://github.com/the-robot-lives/doc-pointers/releases/latest/download"
  INSTALL_HOME="${HOME}/.local/share/doc-pointers"
  TMP="$(mktemp -d)"; trap "rm -rf \"$TMP\"" EXIT
  curl -fsSL "${BASE}/${PKG}.tar.gz" -o "${TMP}/${PKG}.tar.gz"
  curl -fsSL "${BASE}/SHA256SUMS" -o "${TMP}/SHA256SUMS"
  if command -v sha256sum >/dev/null 2>&1; then
    (cd "$TMP" && sha256sum --ignore-missing -c SHA256SUMS)
  else
    (cd "$TMP" && shasum -a 256 --ignore-missing -c SHA256SUMS)
  fi
  rm -rf "$INSTALL_HOME" && mkdir -p "$INSTALL_HOME" "${HOME}/.local/bin"
  tar -xzf "${TMP}/${PKG}.tar.gz" -C "$INSTALL_HOME" --strip-components=1
  ln -sf "${INSTALL_HOME}/bin/doc-pointers" "${HOME}/.local/bin/doc-pointers"
  ln -sf "${INSTALL_HOME}/bin/doc-pointers-mcp" "${HOME}/.local/bin/doc-pointers-mcp"
'
```

See [INSTALL.md](INSTALL.md) for checksum verification (`SHA256SUMS`), full harness config files, HTTP mode, and troubleshooting.

## MCP Client Install (Standalone)

Once `doc-pointers-mcp` is on your `PATH`, register it with your agent harness (pass `--root /ABS/project` to pin a repository root, and `--write` to enable write tools):

- **Claude Code:**
  ```sh
  claude mcp add doc-pointers -- doc-pointers-mcp
  ```
- **Antigravity (`agy`):**
  ```sh
  agy mcp add doc-pointers -- doc-pointers-mcp
  ```
  Or in `~/.gemini/config/mcp_config.json`:
  ```json
  {"mcpServers": {"doc-pointers": {"command": "doc-pointers-mcp", "args": ["--root", "/ABS/project"]}}}
  ```
- **Grok Build CLI:**
  ```sh
  grok mcp add doc_pointers -- doc-pointers-mcp
  ```
  Or in `~/.grok/config.toml`:
  ```toml
  [mcp_servers.doc_pointers]
  command = "doc-pointers-mcp"
  args = ["--root", "/ABS/project"]
  ```
- **Codex CLI** (`~/.codex/config.toml`):
  ```toml
  [mcp_servers.doc-pointers]
  command = "doc-pointers-mcp"
  args = ["--root", "/ABS/project"]
  startup_timeout_sec = 60
  ```

## Developing from Source

```bash
mix deps.get
mix compile
mix test
mix doc_pointers.mcp.stdio --root /path/to/project   # stdio MCP (default read-only)
DOC_POINTERS_PORT=4242 mix doc_pointers.mcp.server --root /path/to/project   # optional HTTP
make standalone-package                              # builds dist/doc-pointers-<os>-<arch>.tar.gz
```

`--root` defaults to `DOC_POINTERS_ROOT` or cwd. Add `--write` (or `DOC_POINTERS_MCP_WRITES=1`) to expose generate/update without per-call `confirm=true` — same flag on the HTTP task. The HTTP listener binds to `127.0.0.1` only, with no auth; its MCP endpoint is `http://127.0.0.1:4242/` (or your selected port). Run `mix compile` once so Mix doesn't print to stdout and corrupt the stdio stream. On launch, either task prints connection commands to stderr, leaving the stdio JSON-RPC stream clean.

## MCP Client Install (From Source Checkout)

Replace `/ABS/doc-pointers` with this checkout and `/ABS/project` with the document root. The launch banner prints these commands with the actual paths and port.

**Stdio (Claude Code and Codex):**

```bash
claude mcp add doc-pointers -- sh -c 'cd "$1" && exec mix doc_pointers.mcp.stdio --root "$2"' sh /ABS/doc-pointers /ABS/project
codex mcp add doc-pointers -- sh -c 'cd "$1" && exec mix doc_pointers.mcp.stdio --root "$2"' sh /ABS/doc-pointers /ABS/project
```

These register a subprocess that starts in the repository and uses the specified document root, regardless of the client's working directory. To enable write tools, add `--write` to the `mix doc_pointers.mcp.stdio` portion of the command.

**HTTP (Claude Code and Codex):** Start `mix doc_pointers.mcp.server` first, then register its URL:

```bash
claude mcp add --transport http doc-pointers http://127.0.0.1:4242/
codex mcp add doc-pointers --url http://127.0.0.1:4242/
```

**Claude Desktop** (`claude_desktop_config.json`):

```json
{"mcpServers": {"doc-pointers": {"command": "mix", "args": ["doc_pointers.mcp.stdio"], "cwd": "/ABS/doc-pointers"}}}
```

**Cursor** (`.cursor/mcp.json`): same JSON object as Claude Desktop.

**VS Code** (`.vscode/mcp.json`):

```json
{"servers": {"doc-pointers": {"type": "stdio", "command": "mix", "args": ["doc_pointers.mcp.stdio"], "cwd": "/ABS/doc-pointers"}}}
```

**Codex** (`~/.codex/config.toml`):

```toml
[mcp_servers.doc-pointers]
command = "mix"
args = ["doc_pointers.mcp.stdio"]
cwd = "/ABS/doc-pointers"
startup_timeout_sec = 60
```
