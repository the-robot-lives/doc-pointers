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
    if root = opts[:root] do
      Application.put_env(:doc_pointers, :boot_root, root)
    end

    try do
      {:ok, _} = Application.ensure_all_started(:doc_pointers)
    after
      Application.delete_env(:doc_pointers, :boot_root)
    end

    Runtime.configure!(Keyword.delete(opts, :root))
  end

  @doc """
  Starts the standalone MCP server over stdio.
  """
  def mcp_stdio(args \\ []) do
    Logger.configure(level: :warning)
    opts = Runtime.parse(args)
    boot!(opts)
    Runtime.start_stdio!()
    print_standalone_stdio_banner!(opts)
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
  def print_standalone_stdio_banner!(opts) do
    root =
      (opts[:root] || System.get_env("DOC_POINTERS_ROOT") ||
         Application.get_env(:doc_pointers, :root) || File.cwd!())
      |> Path.expand()

    IO.puts(:stderr, "doc-pointers MCP ready on stdio (root: #{root})")
  end
end
