defmodule DocPointers.MCP.Runtime do
  @moduledoc false

  @default_port 4242
  @loopback {127, 0, 0, 1}

  def parse(args) do
    {opts, _rest, _invalid} =
      OptionParser.parse(args,
        strict: [root: :string, port: :integer, write: :boolean],
        aliases: [w: :write]
      )

    opts
  end

  # Mix tasks must select the root before app.start initializes the Store.
  # Changing it afterwards repeats the monorepo scan and can time out on a
  # large checkout. The override is temporary so later Store reconfiguration
  # does not disagree with a mutated process environment.
  def boot!(opts) do
    if root = opts[:root] do
      Application.put_env(:doc_pointers, :boot_root, root)
    end

    try do
      Mix.Task.run("app.start")
    after
      Application.delete_env(:doc_pointers, :boot_root)
    end

    configure!(Keyword.delete(opts, :root))
  end

  def configure!(opts) do
    if root = opts[:root] do
      DocPointers.Store.set_root(root)
    end

    Application.put_env(:doc_pointers, :mcp_writes, writes_enabled?(opts))
    :ok
  end

  def writes_enabled?(opts) do
    opts[:write] == true or env_flag?("DOC_POINTERS_MCP_WRITES")
  end

  def env_flag?(name) do
    System.get_env(name) in ["1", "true", "TRUE", "yes", "YES"]
  end

  def port(opts) do
    cond do
      is_integer(opts[:port]) -> opts[:port]
      p = System.get_env("DOC_POINTERS_PORT") -> String.to_integer(p)
      true -> @default_port
    end
  end

  def start_stdio! do
    Logger.configure(level: :warning)
    force_byte_mode_stdio()

    {:ok, _pid} =
      Supervisor.start_link([{DocPointers.MCP, transport: :stdio}],
        strategy: :one_for_one,
        name: DocPointers.MCP.Supervisor
      )

    :ok
  end

  # JSON-RPC is UTF-8 on the wire, and Jason owns all encoding. The BEAM's
  # standard-io device, however, follows the host locale: under a UTF-8
  # locale, IO.binwrite re-encodes latin1-interpreted binaries (hieroglyph
  # tokens leave double-encoded) and IO.binread stalls on multibyte lines
  # (token-keyed lookups hang until the client times out). Forcing the device
  # into binary + latin1 makes both directions raw byte passthrough; the JSON
  # layer never sees the difference. Idempotent; failures are non-fatal
  # (e.g. no group leader under some test harnesses).
  defp force_byte_mode_stdio do
    try do
      :io.setopts(:standard_io, [{:binary, true}, {:encoding, :latin1}])
      :ok
    rescue
      _ -> :ok
    catch
      _, _ -> :ok
    end
  end

  # Loopback by default; hosted deployments set DOC_POINTERS_BIND=0.0.0.0 so
  # the cluster Service can reach the pod (auth then comes via
  # DOC_POINTERS_AUTH_URL / DOC_POINTERS_AUTH_TOKEN — see DocPointers.MCP.Auth).
  defp bind_ip do
    case System.get_env("DOC_POINTERS_BIND") do
      nil ->
        @loopback

      "0.0.0.0" ->
        {0, 0, 0, 0}

      other ->
        case :inet.parse_address(String.to_charlist(other)) do
          {:ok, ip} -> ip
          _ -> @loopback
        end
    end
  end

  def start_http!(port) do
    children = [
      DocPointers.MCP,
      {Bandit,
       plug: {DocPointers.MCP.HTTPPlug, server: DocPointers.MCP},
       scheme: :http,
       port: port,
       ip: bind_ip()}
    ]

    {:ok, _pid} =
      Supervisor.start_link(children,
        strategy: :one_for_one,
        name: DocPointers.MCP.Supervisor
      )

    :ok
  end
end
