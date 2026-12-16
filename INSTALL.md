# Installing `doc-pointers` (Standalone — No Elixir or Rust Required)

Prebuilt standalone archives bundle the compiled Rust `doc-pointers` CLI, a self-contained Erlang/Elixir OTP release, and the `doc-pointers-mcp` launcher wrapper. You do **not** need Elixir, Erlang, Mix, or Rust installed.

Supported release targets:

| Platform | Archive |
|---|---|
| macOS (Apple Silicon) | `doc-pointers-darwin-arm64.tar.gz` |
| Linux (x86_64) | `doc-pointers-linux-amd64.tar.gz` |

---

## One-Command Install (GitHub Releases)

Installs into `~/.local/share/doc-pointers` and links `doc-pointers` + `doc-pointers-mcp` into `~/.local/bin`:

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
  BIN_DIR="${HOME}/.local/bin"
  TMP="$(mktemp -d)"
  trap "rm -rf \"$TMP\"" EXIT
  curl -fsSL "${BASE}/${PKG}.tar.gz" -o "${TMP}/${PKG}.tar.gz"
  curl -fsSL "${BASE}/SHA256SUMS" -o "${TMP}/SHA256SUMS"
  if command -v sha256sum >/dev/null 2>&1; then
    (cd "$TMP" && sha256sum --ignore-missing -c SHA256SUMS)
  else
    (cd "$TMP" && shasum -a 256 --ignore-missing -c SHA256SUMS)
  fi
  rm -rf "$INSTALL_HOME"
  mkdir -p "$INSTALL_HOME" "$BIN_DIR"
  tar -xzf "${TMP}/${PKG}.tar.gz" -C "$INSTALL_HOME" --strip-components=1
  ln -sf "${INSTALL_HOME}/bin/doc-pointers" "${BIN_DIR}/doc-pointers"
  ln -sf "${INSTALL_HOME}/bin/doc-pointers-mcp" "${BIN_DIR}/doc-pointers-mcp"
  echo "Installed doc-pointers and doc-pointers-mcp to ${BIN_DIR}"
'
```

Make sure `~/.local/bin` is on your `PATH`, then verify:

```sh
doc-pointers --help
doc-pointers-mcp --help
```

> **Pinning a specific version:** replace `/releases/latest/download` with `/releases/download/vX.Y.Z`.

---

## MCP Client Configuration

By default, `doc-pointers-mcp` serves over **stdio** in **read-only** mode (`doc-pointer/lookup`, `doc-pointer/list`) using the current working directory (or `DOC_POINTERS_ROOT`). Pass `--root /ABS/project` to pin a repository root, and `--write` (or `DOC_POINTERS_MCP_WRITES=1`) to expose write tools without per-call `confirm=true`.

### Claude Code

```sh
claude mcp add doc-pointers -- doc-pointers-mcp
```

With an explicit project root (and optional write tools):

```sh
claude mcp add doc-pointers -- doc-pointers-mcp --root /ABS/project
# or with write tools enabled:
claude mcp add doc-pointers -- doc-pointers-mcp --root /ABS/project --write
```

### Antigravity (`agy`)

Via CLI:

```sh
agy mcp add doc-pointers -- doc-pointers-mcp
```

Or add to `~/.gemini/config/mcp_config.json`:

```json
{
  "mcpServers": {
    "doc-pointers": {
      "command": "doc-pointers-mcp",
      "args": ["--root", "/ABS/project"]
    }
  }
}
```

### Grok Build CLI

Via CLI:

```sh
grok mcp add doc_pointers -- doc-pointers-mcp
```

Or add to `~/.grok/config.toml`:

```toml
[mcp_servers.doc_pointers]
command = "doc-pointers-mcp"
args = ["--root", "/ABS/project"]
```

### Codex CLI

Via CLI:

```sh
codex mcp add doc-pointers -- doc-pointers-mcp
```

Or add to `~/.codex/config.toml`:

```toml
[mcp_servers.doc-pointers]
command = "doc-pointers-mcp"
args = ["--root", "/ABS/project"]
startup_timeout_sec = 60
```

### Optional: Loopback Streamable HTTP Mode

If your client connects over HTTP instead of stdio:

```sh
doc-pointers-mcp --http --port 4242 --root /ABS/project
```

The MCP endpoint listens on `http://127.0.0.1:4242/` (loopback-only, no auth).

---

## Building a Standalone Package from Source

If you have Elixir (`~> 1.18`, OTP 28/29) and Rust (`cargo`) installed and want to build the standalone tarball locally:

```sh
MIX_ENV=prod mix deps.get --only prod
make standalone-package
```

This creates `dist/doc-pointers-<os>-<arch>.tar.gz` containing:

```text
doc-pointers-<os>-<arch>/
├── bin/
│   ├── doc-pointers       # Prebuilt standalone Rust CLI binary
│   └── doc-pointers-mcp   # Thin launcher wrapper for the bundled OTP release
├── release/               # Self-contained Elixir/Erlang OTP release (includes ERTS)
├── README.md
└── INSTALL.md
```

## Troubleshooting

- **macOS Gatekeeper warning on downloaded binaries:** clear the quarantine attribute on the extracted install directory: `xattr -dr com.apple.quarantine ~/.local/share/doc-pointers`.
- **Command not found:** add `export PATH="$HOME/.local/bin:$PATH"` to your shell profile (`~/.zshrc` or `~/.bashrc`).
- **Custom release binary location:** set `DOC_POINTERS_RELEASE_BIN=/path/to/release/bin/doc_pointers` if you relocate the OTP release directory separately from `bin/`.
