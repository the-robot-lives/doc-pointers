defmodule DocPointers.Roots do
  @moduledoc """
  Multi-root support for a single (shared, long-running) MCP server.

  The server has one *primary* root (the default `DocPointers.Store`, set by
  `--root`). Additional *allowed* roots come from repeatable `--allow-root PATH`
  and/or `DOC_POINTERS_ALLOWED_ROOTS` (`:`-separated). A tool call targets
  another project by passing `root` (absolute, inside an allowed root) or an
  absolute `file_path`/`location`; otherwise it uses the primary store.

  Each distinct project root gets its own lazily-started Store (registered in
  `DocPointers.StoreRegistry`), so owning-repo routing — each git repo /
  submodule keeps its own `.meta/pointers.yaml` — works exactly as it does for
  the primary root.

  Project root for an absolute path: the outermost directory holding a `.git`
  entry between the allowed root and the path (the superproject, which then
  routes to submodule stores). If none, the allowed root itself.
  """

  alias DocPointers.Store

  @registry DocPointers.StoreRegistry
  @supervisor DocPointers.StoreSupervisor

  @doc "Primary root plus every configured allowed root (expanded, de-duplicated)."
  def allowed do
    extra =
      Application.get_env(:doc_pointers, :allowed_roots, []) ++
        ((System.get_env("DOC_POINTERS_ALLOWED_ROOTS") || "")
         |> String.split(":", trim: true))

    [primary() | extra]
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.map(&Path.expand/1)
    |> Enum.uniq()
  end

  def primary do
    case Process.whereis(Store) do
      nil -> nil
      _pid -> GenServer.call(Store, :root)
    end
  end

  @doc """
  Select the store for this call and run `fun` with it.

  `fun` receives the args with absolute path fields (`file_path`, `file_prefix`)
  rewritten relative to the selected root.
  """
  def with_root(args, path_keys \\ [:file_path, :file_prefix], fun) do
    with {:ok, root} <- resolve(args, path_keys) do
      args = relativize(args, path_keys, root)

      if root == primary() do
        fun.(args)
      else
        with {:ok, server} <- server_for(root) do
          Store.with_server(server, fn -> fun.(args) end)
        end
      end
    end
  end

  @doc "Resolve the project root for a call: explicit `root`, else an absolute path, else primary."
  def resolve(args, path_keys \\ [:file_path, :file_prefix]) do
    explicit = fetch(args, :root)

    absolute =
      Enum.find_value(path_keys, fn key ->
        case fetch(args, key) do
          path when is_binary(path) and path != "" ->
            if Path.type(path) == :absolute, do: path

          _ ->
            nil
        end
      end)

    cond do
      is_binary(explicit) and explicit != "" -> resolve_explicit(explicit)
      absolute -> resolve_path(absolute)
      true -> {:ok, primary()}
    end
  end

  @doc "Project root owning an absolute path, if the path lies inside an allowed root."
  def resolve_path(path) do
    path = Path.expand(path)

    case containing_allowed(path) do
      nil ->
        {:error, not_allowed(path)}

      allowed ->
        primary = primary()

        if allowed == primary or inside?(primary, path) do
          {:ok, primary}
        else
          {:ok, project_root(allowed, path)}
        end
    end
  end

  defp resolve_explicit(root) do
    if Path.type(root) == :absolute,
      do: check_explicit(Path.expand(root)),
      else: {:error, "root must be an absolute path"}
  end

  defp check_explicit(root) do
    cond do
      is_nil(containing_allowed(root)) -> {:error, not_allowed(root)}
      not File.dir?(root) -> {:error, "root is not a directory: #{root}"}
      true -> {:ok, root}
    end
  end

  defp containing_allowed(path) do
    allowed()
    |> Enum.filter(&inside?(&1, path))
    |> Enum.max_by(&byte_size/1, fn -> nil end)
  end

  defp inside?(nil, _path), do: false
  defp inside?(root, path), do: path == root or String.starts_with?(path, root <> "/")

  # Outermost git checkout between `allowed` and `path` (inclusive).
  defp project_root(allowed, path) do
    rel = Path.relative_to(path, allowed)
    segments = if rel == path, do: [], else: Path.split(rel)

    candidates =
      Enum.scan([allowed | segments], fn segment, acc -> Path.join(acc, segment) end)

    Enum.find(candidates, allowed, &File.exists?(Path.join(&1, ".git")))
  end

  defp relativize(args, path_keys, root) do
    Enum.reduce(path_keys, args, fn key, acc ->
      case fetch(acc, key) do
        path when is_binary(path) ->
          if Path.type(path) == :absolute and inside?(root, Path.expand(path)) do
            put(acc, key, Path.relative_to(Path.expand(path), root))
          else
            acc
          end

        _ ->
          acc
      end
    end)
  end

  @doc "Store server for `root`, starting it on first use."
  def server_for(root) do
    name = {:via, Registry, {@registry, root}}

    case Registry.lookup(@registry, root) do
      [{_pid, _}] ->
        {:ok, name}

      [] ->
        case DynamicSupervisor.start_child(@supervisor, {Store, root: root, name: name}) do
          {:ok, _pid} -> {:ok, name}
          {:error, {:already_started, _pid}} -> {:ok, name}
          {:error, reason} -> {:error, "cannot open store at #{root}: #{inspect(reason)}"}
        end
    end
  end

  defp not_allowed(path) do
    "#{path} is outside the project root and the allowed roots (#{Enum.join(allowed(), ", ")}); " <>
      "start the server with --allow-root PATH or DOC_POINTERS_ALLOWED_ROOTS"
  end

  defp fetch(args, key) when is_map(args), do: Map.get(args, key) || Map.get(args, to_string(key))
  defp fetch(_args, _key), do: nil

  defp put(args, key, value) do
    if Map.has_key?(args, key),
      do: Map.put(args, key, value),
      else: Map.put(args, to_string(key), value)
  end
end
