defmodule Mix.Tasks.DocPointers.Cli do
  @shortdoc "Run the doc-pointers JSON-lines store backend"
  @moduledoc """
  Reads one JSON request per stdin line and writes one JSON response per stdout line.

      mix doc_pointers.cli --root /path/to/project

  Operations are `status` (or `list`) and `reconcile`. Reconcile accepts
  `records` and a boolean `write` flag; omission of `write` is a dry run.
  Diagnostics belong on stderr because stdout is the protocol stream.
  """
  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(args) do
    opts = DocPointers.MCP.Runtime.parse(args)
    Application.put_env(:doc_pointers, :skip_legacy_import, true)
    DocPointers.MCP.Runtime.boot!(opts)
    DocPointers.CLI.run_loop()
  end
end
