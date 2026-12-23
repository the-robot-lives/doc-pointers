defmodule DocPointers.RootsTest do
  use ExUnit.Case

  alias DocPointers.MCP.Tools.{Generate, GenerateBatch, List, Lookup}
  alias DocPointers.{Roots, Store}

  setup do
    base =
      Path.join(System.tmp_dir!(), "doc_pointers_roots_#{System.unique_integer([:positive])}")

    primary = Path.join(base, "primary")
    allowed = Path.join(base, "workspace")
    project = Path.join(allowed, "proj")
    outside = Path.join(base, "outside")

    for dir <- [primary, Path.join(project, "lib"), outside], do: File.mkdir_p!(dir)
    File.write!(Path.join(project, "lib/a.ex"), "defmodule A do\n  def run, do: :ok\nend\n")
    File.write!(Path.join(outside, "x.ex"), "x\n")
    {_, 0} = System.cmd("git", ["init", "-q"], cd: project)

    Store.set_root(primary)
    Application.put_env(:doc_pointers, :allowed_roots, [allowed])

    on_exit(fn ->
      Application.delete_env(:doc_pointers, :allowed_roots)
      File.rm_rf!(base)
    end)

    {:ok, primary: primary, allowed: allowed, project: project, outside: outside}
  end

  test "absolute paths resolve to the owning git project inside an allowed root", ctx do
    assert Roots.allowed() == [ctx.primary, ctx.allowed]
    assert Roots.resolve_path(Path.join(ctx.project, "lib/a.ex")) == {:ok, ctx.project}
    assert Roots.resolve_path(Path.join(ctx.primary, "lib/x.ex")) == {:ok, ctx.primary}
    assert {:error, message} = Roots.resolve_path(Path.join(ctx.outside, "x.ex"))
    assert message =~ "outside the project root and the allowed roots"
  end

  test "generate with an absolute file_path writes the owning project's store", ctx do
    assert {:ok, result} =
             Generate.call(
               %{
                 file_path: Path.join(ctx.project, "lib/a.ex"),
                 function_name: "run",
                 description: "runs",
                 confirm: true
               },
               nil
             )

    assert result.file_path == "lib/a.ex"
    assert File.read!(Path.join(ctx.project, ".meta/pointers.yaml")) =~ "lib/a.ex"
    refute File.exists?(Path.join(ctx.primary, ".meta/pointers.yaml"))

    # Primary store does not see it; the explicit root does.
    assert {:ok, %{count: 0}} = Lookup.call(%{token: result.token}, nil)

    assert {:ok, %{count: 1, results: [record]}} =
             Lookup.call(%{token: result.token, root: ctx.project}, nil)

    assert hd(record["snippets"])["content"] =~ "def run"

    assert {:ok, %{total: 1}} = List.call(%{file_prefix: Path.join(ctx.project, "lib/")}, nil)
  end

  test "batch entries route per absolute location and reject disallowed paths", ctx do
    assert {:ok, %{count: 1, failed: [failure]}} =
             GenerateBatch.call(
               %{
                 confirm: true,
                 entries: [
                   %{name: "run", location: Path.join(ctx.project, "lib/a.ex")},
                   %{name: "x", location: Path.join(ctx.outside, "x.ex")}
                 ]
               },
               nil
             )

    assert failure.error =~ "outside the project root and the allowed roots"
    assert File.exists?(Path.join(ctx.project, ".meta/pointers.yaml"))
  end

  test "explicit root must be inside an allowed root", ctx do
    assert {:error, message} = Lookup.call(%{token: "abcd", root: ctx.outside}, nil)
    assert message =~ "outside the project root and the allowed roots"

    assert {:error, "root must be an absolute path"} =
             Lookup.call(%{token: "a", root: "rel"}, nil)
  end
end
