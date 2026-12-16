defmodule DocPointers.ReleaseTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias DocPointers.CLI
  alias DocPointers.Release
  alias DocPointers.Store

  setup do
    original_writes = Application.get_env(:doc_pointers, :mcp_writes)
    original_root = Store.root()

    root =
      Path.join(System.tmp_dir!(), "doc_pointers_release_#{System.unique_integer([:positive])}")

    File.mkdir_p!(root)
    Store.set_root(root)

    on_exit(fn ->
      Store.set_root(original_root)

      if is_nil(original_writes) do
        Application.delete_env(:doc_pointers, :mcp_writes)
      else
        Application.put_env(:doc_pointers, :mcp_writes, original_writes)
      end

      File.rm_rf!(root)
    end)

    {:ok, root: root}
  end

  test "boot!/1 configures Store root and mcp_writes without Mix and cleans up :boot_root", %{
    root: root
  } do
    other_root =
      Path.join(
        System.tmp_dir!(),
        "doc_pointers_release_other_#{System.unique_integer([:positive])}"
      )

    File.mkdir_p!(other_root)

    try do
      assert Store.root() == Path.expand(root)

      assert :ok = Release.boot!(root: other_root, write: true)
      assert Store.root() == Path.expand(other_root)
      assert Application.get_env(:doc_pointers, :mcp_writes) == true
      assert Application.get_env(:doc_pointers, :boot_root) == nil

      assert :ok = Release.boot!(write: false)
      assert Store.root() == Path.expand(other_root)
      assert Application.get_env(:doc_pointers, :mcp_writes) == false
    after
      Store.set_root(root)
      File.rm_rf!(other_root)
    end
  end

  test "print_standalone_stdio_banner!/1 writes active Store root to stderr only", %{root: root} do
    stdout =
      capture_io(fn ->
        stderr =
          capture_io(:stderr, fn ->
            Release.print_standalone_stdio_banner!(root: "/ignored/override")
          end)

        send(self(), {:stderr, stderr})
      end)

    assert stdout == ""
    assert_received {:stderr, stderr}
    assert stderr =~ "doc-pointers MCP ready on stdio (root: #{Path.expand(root)})"
  end

  test "CLI.handle_line/1 dispatches status, list, reconcile, and errors", %{root: root} do
    status = CLI.handle_line(~s({"op":"status"}))
    assert status.ok == true
    assert status.root == root
    assert status.schema == "pointers-yaml-v1"
    assert status.records == []

    list = CLI.handle_line(~s({"op":"list"}))
    assert list.ok == true
    assert list.records == []

    reconcile =
      CLI.handle_line(
        Jason.encode!(%{
          "op" => "reconcile",
          "write" => false,
          "records" => [
            %{
              "token" => "𓳔𔐮𔘟𔄵",
              "file_path" => "lib/a.ex",
              "line" => 1,
              "function" => "a",
              "description" => "desc",
              "kind" => "function"
            }
          ]
        })
      )

    assert reconcile.ok == true
    assert reconcile.changed == true
    assert reconcile.inserted == 1

    bad_write = CLI.handle_line(~s({"op":"reconcile","write":"yes","records":[]}))
    assert bad_write == %{ok: false, error: "write must be a boolean"}

    unknown = CLI.handle_line(~s({"op":"nope"}))
    assert unknown == %{ok: false, error: "unknown operation"}

    invalid_json = CLI.handle_line("{bad json")
    assert invalid_json.ok == false
    assert is_binary(invalid_json.error)
  end
end
