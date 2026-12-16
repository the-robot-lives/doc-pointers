defmodule DocPointers.CLI do
  @moduledoc """
  JSON-lines store backend shared by `Mix.Tasks.DocPointers.Cli` and
  `DocPointers.Release.cli/1`.
  """

  @schema "pointers-yaml-v1"

  @doc """
  Reads one JSON request per stdin line and writes one JSON response per stdout line.
  """
  def run_loop do
    :io.setopts(:standard_io, [{:binary, true}, {:encoding, :latin1}])

    IO.binstream(:stdio, :line)
    |> Enum.each(fn line ->
      response = handle_line(line)
      IO.binwrite(:stdio, Jason.encode!(response) <> "\n")
    end)
  end

  @doc false
  def handle_line(line) do
    try do
      line |> Jason.decode!() |> dispatch()
    rescue
      error -> %{ok: false, error: Exception.message(error)}
    end
  end

  @doc false
  def dispatch(%{"op" => op}) when op in ["status", "list"] do
    snapshot = DocPointers.Store.snapshot()
    %{ok: true, root: snapshot.root, schema: @schema, records: snapshot.records}
  end

  def dispatch(%{"op" => "reconcile"} = request) do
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

  def dispatch(_), do: %{ok: false, error: "unknown operation"}

  defp validate_write(request) do
    if Map.get(request, "write", false) in [true, false] do
      :ok
    else
      {:error, "write must be a boolean"}
    end
  end
end
