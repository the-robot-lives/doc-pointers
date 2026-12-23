defmodule DocPointers.CLITest do
  use ExUnit.Case

  alias DocPointers.{CLI, Store}

  setup do
    root = Path.join(System.tmp_dir!(), "doc_pointers_cli_#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)
    Store.set_root(root)
    on_exit(fn -> File.rm_rf!(root) end)
    {:ok, root: root}
  end

  test "status and dry-run reconcile keep the JSON-lines contract", %{root: root} do
    assert %{ok: true, schema: "pointers-yaml-v1", records: [], root: ^root} =
             CLI.handle_line(~s({"op":"status"}\n))

    record = %{
      "uuid" => "550e8400-e29b-51d4-a716-446655440000",
      "file_path" => "lib/a.ex",
      "function" => "run",
      "description" => "runs",
      "kind" => "function"
    }

    line = Jason.encode!(%{op: "reconcile", records: [record], write: false})
    assert %{ok: true, changed: true, inserted: 1} = CLI.handle_line(line)
    refute File.exists?(Path.join(root, ".meta/pointers.yaml"))
  end

  test "errors are reported in-band" do
    assert %{ok: false, error: "unknown operation"} = CLI.handle_line(~s({"op":"nope"}))

    assert %{ok: false, error: "write must be a boolean"} =
             CLI.handle_line(~s({"op":"reconcile","records":[],"write":"yes"}))

    assert %{ok: false} = CLI.handle_line("not json")
  end
end
