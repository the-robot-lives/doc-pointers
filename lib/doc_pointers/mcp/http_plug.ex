defmodule DocPointers.MCP.HTTPPlug do
  @moduledoc """
  〚🔌:7f3a1c42-9d51-4e8a-b2c7-1e6f0a55d002〛 DocPointers.MCP.HTTPPlug :: Composes the auth plug in front of the MCP StreamableHTTP plug, plus an unauthenticated /health endpoint for cluster probes.
  """
  @behaviour Plug

  import Plug.Conn

  def init(opts) do
    %{
      server: Keyword.get(opts, :server, DocPointers.MCP),
      auth: DocPointers.MCP.Auth.init(opts)
    }
  end

  def call(conn, %{server: server, auth: auth}) do
    if conn.path_info == ["health"] do
      send_resp(conn, 200, "ok")
    else
      conn = DocPointers.MCP.Auth.call(conn, auth)

      if conn.halted do
        conn
      else
        opts = Noizu.MCP.Transport.StreamableHTTP.Plug.init(server: server)
        Noizu.MCP.Transport.StreamableHTTP.Plug.call(conn, opts)
      end
    end
  end
end
