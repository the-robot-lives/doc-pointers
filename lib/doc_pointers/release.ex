defmodule DocPointers.Release do
  @moduledoc """
  Release entrypoints for standalone OTP distributions built via `mix release`.

  Unlike `Mix.Tasks.DocPointers.*`, these functions boot `:doc_pointers` directly
  with `Application.ensure_all_started/1` and require no Mix or Elixir toolchain
  on the target machine.
  """

  alias DocPointers.MCP.ConnectionHelp
  alias DocPointers.MCP.Runtime

  @doc """
  Boots `:doc_pointers` with the given runtime options (without Mix) and applies
  MCP write configuration.
  """
  def boot!(opts \\ []) do
    root = opts[:root]

    if root do
      Application.put_env(:doc_pointers, :boot_root, root)
    end

    started =
      try do
        {:ok, started} = Application.ensure_all_started(:doc_pointers)
        started
      after
        Application.delete_env(:doc_pointers, :boot_root)
      end

    configure_opts =
      if root && :doc_pointers not in started do
        opts
      else
        Keyword.delete(opts, :root)
      end

    Runtime.configure!(configure_opts)
  end

  @doc """
  Starts the standalone MCP server over stdio.
  """
  def mcp_stdio(args \\ []) do
    Logger.configure(level: :warning)
    opts = Runtime.parse(args)
    boot!(opts)
    Runtime.start_stdio!()
    print_standalone_stdio_banner!()
    Process.sleep(:infinity)
  end

  @doc """
  Starts the standalone MCP server over loopback Streamable HTTP.
  """
  def mcp_server(args \\ []) do
    opts = Runtime.parse(args)
    boot!(opts)
    port = Runtime.port(opts)
    Runtime.start_http!(port)
    ConnectionHelp.print_http!(port, opts)
    Process.sleep(:infinity)
  end

  @doc """
  Runs the JSON-lines store backend used by the standalone Rust `doc-pointers` CLI.
  """
  def cli(args \\ []) do
    Logger.configure(level: :warning)
    opts = Runtime.parse(args)
    Application.put_env(:doc_pointers, :skip_legacy_import, true)
    boot!(opts)
    DocPointers.CLI.run_loop()
  end

  @doc false
  def print_standalone_stdio_banner!(_opts \\ []) do
    root = DocPointers.Store.root()
    IO.puts(:stderr, "doc-pointers MCP ready on stdio (root: #{root})")
  end
end
