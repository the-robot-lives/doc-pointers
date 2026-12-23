defmodule DocPointers.CLI do
  @moduledoc """
  JSON-lines store backend used by the Rust `doc-pointers` CLI.

  Reads one JSON request per stdin line and writes one JSON response per stdout
  line. Operations are `status` (or `list`) and `reconcile`. Reconcile accepts
  `records` and a boolean `write` flag; omission of `write` is a dry run.
  Diagnostics belong on stderr because stdout is the protocol stream.

  Two entry points share this loop:

    * `mix doc_pointers.cli --root ROOT` (development; compiles on demand)
    * the prebuilt escript: `escript doc_pointers` with the root in
      `DOC_POINTERS_CLI_ROOT`. The Rust CLI builds it once per source
      fingerprint and runs it directly, so normal calls never compile.
  """

  @schema "pointers-yaml-v1"

  @doc "Escript entry point: boot the store at `DOC_POINTERS_CLI_ROOT` and serve stdin."
  def main(_argv \\ []) do
    root = System.get_env("DOC_POINTERS_CLI_ROOT") || File.cwd!()
    Application.put_env(:doc_pointers, :skip_legacy_import, true)
    Application.put_env(:doc_pointers, :boot_root, root)

    try do
      {:ok, _} = Application.ensure_all_started(:doc_pointers)
    after
      Application.delete_env(:doc_pointers, :boot_root)
    end

    serve()
  end

  @doc "Serve JSON-lines requests from stdin until EOF."
  def serve do
    :io.setopts(:standard_io, [{:binary, true}, {:encoding, :latin1}])

    IO.binstream(:stdio, :line)
    |> Enum.each(fn line ->
      IO.binwrite(:stdio, Jason.encode!(handle_line(line)) <> "\n")
    end)
  end

  @doc false
  def handle_line(line) do
    line |> Jason.decode!() |> dispatch()
  rescue
    error -> %{ok: false, error: Exception.message(error)}
  end

  defp dispatch(%{"op" => op}) when op in ["status", "list"] do
    snapshot = DocPointers.Store.snapshot()
    %{ok: true, root: snapshot.root, schema: @schema, records: snapshot.records}
  end

  defp dispatch(%{"op" => "reconcile"} = request) do
    with :ok <- validate_write(request),
         {:ok, result} <-
           DocPointers.Store.reconcile(request["records"], request["write"] == true) do
      snapshot = DocPointers.Store.snapshot()

      %{
        ok: true,
        root: snapshot.root,
        schema: @schema,
        changed: result.changed,
        inserted: result.inserted,
        updated: result.updated,
        records: result.records
      }
    else
      {:error, reason} -> %{ok: false, error: reason}
    end
  end

  defp dispatch(_), do: %{ok: false, error: "unknown operation"}

  defp validate_write(request) do
    if Map.get(request, "write", false) in [true, false] do
      :ok
    else
      {:error, "write must be a boolean"}
    end
  end
end
