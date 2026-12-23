defmodule Mix.Tasks.DocPointers.Cli do
  @shortdoc "Run the doc-pointers JSON-lines store backend"
  @moduledoc """
  Reads one JSON request per stdin line and writes one JSON response per stdout line.

      mix doc_pointers.cli --root /path/to/project

  Protocol: see `DocPointers.CLI`. The Rust CLI normally runs the prebuilt
  release instead (no compile per call); `DOC_POINTERS_BACKEND=mix` forces
  this task.
  """
  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(args) do
    opts = DocPointers.MCP.Runtime.parse(args)
    Application.put_env(:doc_pointers, :skip_legacy_import, true)
    DocPointers.MCP.Runtime.boot!(opts)
    DocPointers.CLI.serve()
  end
end
