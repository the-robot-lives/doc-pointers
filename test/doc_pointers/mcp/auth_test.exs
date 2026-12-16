defmodule DocPointers.MCP.AuthTest do
  use ExUnit.Case, async: false

  @moduledoc """
  〚🔌:7f3a1c42-9d51-4e8a-b2c7-1e6f0a55d002〛 Auth mode + delegated-endpoint tests.

  The delegated mode probes a stub platform served by Bandit on a random
  loopback port: bootstrap-first (browser-bootstrap, {"key": …} body) with
  the token endpoint (`/api/mcp/token`, Bearer header) as fallback — see
  DocPointers.MCP.Auth for the coupling rationale (mint_enabled? 410 gate).
  """

  import Plug.Test

  @table :doc_pointers_auth_cache

  # -- stub platform ---------------------------------------------------------

  defmodule StubPlug do
    import Plug.Conn

    def init(opts), do: opts

    def call(conn, agent) do
      {:ok, body, conn} = read_body(conn)

      Agent.update(agent, fn state ->
        %{state | requests: [%{path: conn.request_path, body: body} | state.requests]}
      end)

      status =
        Agent.get(agent, fn state ->
          Map.get(state.statuses, conn.request_path, 404)
        end)

      conn
      |> put_resp_content_type("application/json")
      |> send_resp(status, Jason.encode!(%{ok: status in 200..299}))
    end
  end

  setup do
    :inets.start()

    if :ets.whereis(@table) != :undefined, do: :ets.delete_all_objects(@table)

    on_exit(fn ->
      System.delete_env("DOC_POINTERS_AUTH_URL")
      System.delete_env("DOC_POINTERS_AUTH_BOOTSTRAP_URL")
      System.delete_env("DOC_POINTERS_AUTH_TOKEN")
      System.delete_env("DOC_POINTERS_AUTH_CACHE_TTL")
    end)

    :ok
  end

  defp start_stub(statuses) do
    {:ok, agent} = Agent.start_link(fn -> %{statuses: statuses, requests: []} end)
    port = :rand.uniform(30_000) + 30_000
    {:ok, _} = Bandit.start_link(plug: {StubPlug, agent}, port: port)
    {:ok, agent, port}
  end

  defp requests(agent), do: Enum.reverse(Agent.get(agent, & &1.requests))
  defp paths(agent), do: requests(agent) |> Enum.map(& &1.path)

  defp conn_with_token(token) do
    conn(:get, "/mcp")
    |> Plug.Conn.put_req_header("authorization", "Bearer " <> token)
  end

  # -- open / static ---------------------------------------------------------

  test "open mode passes without any auth header" do
    assert %Plug.Conn{halted: false} = DocPointers.MCP.Auth.call(conn(:get, "/mcp"), %{})
  end

  test "static mode accepts an allowlisted token and rejects others" do
    System.put_env("DOC_POINTERS_AUTH_TOKEN", "k1, k2")

    assert %Plug.Conn{halted: false, status: nil} =
             DocPointers.MCP.Auth.call(conn_with_token("k2"), %{})

    conn = DocPointers.MCP.Auth.call(conn_with_token("nope"), %{})
    assert conn.halted and conn.status == 401
  end

  test "static mode rejects missing headers" do
    System.put_env("DOC_POINTERS_AUTH_TOKEN", "k1")

    conn = DocPointers.MCP.Auth.call(conn(:get, "/mcp"), %{})
    assert conn.halted and conn.status == 401
  end

  # -- delegated: bootstrap primary -------------------------------------------

  test "delegated mode validates via browser-bootstrap first and never hits the token endpoint" do
    base = "http://127.0.0.1"
    {:ok, agent, port} = start_stub(%{"/api/mcp/browser-bootstrap" => 200})
    System.put_env("DOC_POINTERS_AUTH_URL", "#{base}:#{port}/api/mcp/token")

    assert %Plug.Conn{halted: false, status: nil} =
             DocPointers.MCP.Auth.call(conn_with_token("good-key"), %{})

    assert paths(agent) == ["/api/mcp/browser-bootstrap"]

    assert [%{body: body}] = requests(agent)
    assert Jason.decode!(body) == %{"key" => "good-key"}
  end

  test "delegated mode falls back to the token endpoint when bootstrap answers 410 (mint disabled)" do
    base = "http://127.0.0.1"

    {:ok, agent, port} =
      start_stub(%{"/api/mcp/browser-bootstrap" => 410, "/api/mcp/token" => 200})

    System.put_env("DOC_POINTERS_AUTH_URL", "#{base}:#{port}/api/mcp/token")

    assert %Plug.Conn{halted: false, status: nil} =
             DocPointers.MCP.Auth.call(conn_with_token("good-key"), %{})

    assert paths(agent) == ["/api/mcp/browser-bootstrap", "/api/mcp/token"]
  end

  test "delegated mode rejects when both endpoints reject (401 then 410)" do
    base = "http://127.0.0.1"

    {:ok, agent, port} =
      start_stub(%{"/api/mcp/browser-bootstrap" => 401, "/api/mcp/token" => 410})

    System.put_env("DOC_POINTERS_AUTH_URL", "#{base}:#{port}/api/mcp/token")

    conn = DocPointers.MCP.Auth.call(conn_with_token("bad-key"), %{})
    assert conn.halted and conn.status == 401

    assert paths(agent) == ["/api/mcp/browser-bootstrap", "/api/mcp/token"]
  end

  test "an explicit DOC_POINTERS_AUTH_BOOTSTRAP_URL overrides the derived route" do
    {:ok, agent, port} = start_stub(%{"/bootstrap" => 200, "/api/mcp/token" => 410})

    System.put_env("DOC_POINTERS_AUTH_URL", "http://127.0.0.1:#{port}/api/mcp/token")
    System.put_env("DOC_POINTERS_AUTH_BOOTSTRAP_URL", "http://127.0.0.1:#{port}/bootstrap")

    assert %Plug.Conn{halted: false, status: nil} =
             DocPointers.MCP.Auth.call(conn_with_token("good-key"), %{})

    assert paths(agent) == ["/bootstrap"]
  end

  test "a custom DOC_POINTERS_AUTH_URL without the /api/mcp/token suffix skips the bootstrap probe" do
    {:ok, agent, port} = start_stub(%{"/validate" => 200})

    System.put_env("DOC_POINTERS_AUTH_URL", "http://127.0.0.1:#{port}/validate")

    assert %Plug.Conn{halted: false, status: nil} =
             DocPointers.MCP.Auth.call(conn_with_token("good-key"), %{})

    assert paths(agent) == ["/validate"]
  end

  # -- cache -------------------------------------------------------------------

  test "successful validation is cached for the TTL and skips remote probes" do
    base = "http://127.0.0.1"
    {:ok, agent, port} = start_stub(%{"/api/mcp/browser-bootstrap" => 200})
    System.put_env("DOC_POINTERS_AUTH_URL", "#{base}:#{port}/api/mcp/token")
    System.put_env("DOC_POINTERS_AUTH_CACHE_TTL", "120")

    assert %Plug.Conn{halted: false, status: nil} =
             DocPointers.MCP.Auth.call(conn_with_token("good-key"), %{})

    assert %Plug.Conn{halted: false, status: nil} =
             DocPointers.MCP.Auth.call(conn_with_token("good-key"), %{})

    assert Enum.count(paths(agent)) == 1
  end

  test "failed validation is not cached and retries the next request" do
    base = "http://127.0.0.1"

    {:ok, agent, port} =
      start_stub(%{"/api/mcp/browser-bootstrap" => 401, "/api/mcp/token" => 410})

    System.put_env("DOC_POINTERS_AUTH_URL", "#{base}:#{port}/api/mcp/token")

    for _ <- 1..2 do
      conn = DocPointers.MCP.Auth.call(conn_with_token("bad-key"), %{})
      assert conn.halted and conn.status == 401
    end

    assert Enum.count(paths(agent)) == 4
  end
end
