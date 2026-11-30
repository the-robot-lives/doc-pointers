defmodule DocPointers.MCP.Auth do
  @moduledoc """
  〚🔌:7f3a1c42-9d51-4e8a-b2c7-1e6f0a55d001〛 DocPointers.MCP.Auth :: Bearer-token auth for the hosted HTTP MCP endpoint.

  Three modes, selected by environment (evaluated per request):

    * **open** (default) — no auth. Loopback/dev behaviour is unchanged; the
      documented threat (MCP-SERVICES.md: loopback HTTP is unauthenticated)
      still applies to local use.
    * **delegated** — `DOC_POINTERS_AUTH_URL` set (e.g.
      `https://agentonomi.com/api/mcp/token`). The presented `Authorization:
      Bearer <token>` header (or `x-api-key`) is validated against the
      agentonomi platform so the hosted doc-pointers instance accepts the
      SAME credential set as every other agentonomi MCP surface (one key →
      JWT bootstrap, no second credential system). Two platform endpoints are
      probed, in order:

        1. **Primary — `POST /api/mcp/browser-bootstrap`** (body
           `{"key": <token>}`). Same `MCPApiKeys.verify_api_key/1` validation
           as the token endpoint, but NOT gated behind `LegacyKeys.mint_enabled?`
           — that flag retires key MINTING, and validation is not minting.
           Derived from `DOC_POINTERS_AUTH_URL` (`/api/mcp/token` →
           `/api/mcp/browser-bootstrap`) or set explicitly via
           `DOC_POINTERS_AUTH_BOOTSTRAP_URL`; only probed when the pattern
           matches (or is explicit), so custom validation URLs are never
           probed with a `{"key": …}` body.
        2. **Fallback — `POST /api/mcp/token`** (Bearer header, empty body).
           Kept for platforms where the bootstrap route is absent. Note this
           endpoint answers 410 when the platform has key minting disabled.

      Either answering 2xx accepts the request. Validations are cached by
      SHA-256(token) for `DOC_POINTERS_AUTH_CACHE_TTL` seconds (default 300)
      in an ETS table.
    * **static** — `DOC_POINTERS_AUTH_TOKEN` set (comma-separated allowlist).
      Constant-time comparison; for a pinned service key when delegating to
      the platform is not wanted.

  A request without a valid Bearer header (or `x-api-key`) in a secured mode
  is answered 401 JSON and halted before it reaches the MCP plug.
  """
  @behaviour Plug

  import Plug.Conn

  @cache_table :doc_pointers_auth_cache
  @default_cache_ttl 300

  def init(opts), do: Map.new(opts)

  def call(conn, _opts) do
    case mode() do
      :open -> conn
      :static -> check_static(conn)
      :delegated -> check_delegated(conn)
    end
  end

  defp mode do
    cond do
      present?("DOC_POINTERS_AUTH_URL") -> :delegated
      present?("DOC_POINTERS_AUTH_TOKEN") -> :static
      true -> :open
    end
  end

  defp present?(name), do: (System.get_env(name) || "") != ""

  # -- static ---------------------------------------------------------------

  defp check_static(conn) do
    tokens =
      "DOC_POINTERS_AUTH_TOKEN"
      |> System.get_env("")
      |> String.split(",", trim: true)
      |> Enum.map(&String.trim/1)

    case extract_token(conn) do
      token when is_binary(token) and token != "" ->
        if Enum.any?(tokens, &Plug.Crypto.secure_compare(&1, token)),
          do: conn,
          else: unauthorized(conn)

      _ ->
        unauthorized(conn)
    end
  end

  # -- delegated ------------------------------------------------------------

  defp check_delegated(conn) do
    case extract_token(conn) do
      token when is_binary(token) and token != "" ->
        if authorized?(token), do: conn, else: unauthorized(conn)

      _ ->
        unauthorized(conn)
    end
  end

  defp authorized?(token) do
    ensure_cache!()
    key = :crypto.hash(:sha256, token)

    now = now()

    case :ets.lookup(@cache_table, key) do
      [{^key, until}] when is_integer(until) and until > now -> true
      _ -> validate_remote!(key, token)
    end
  end

  defp validate_remote!(key, token) do
    if validate_via_bootstrap?(token) or validate_via_token_endpoint?(token) do
      :ets.insert(@cache_table, {key, now() + cache_ttl()})
      true
    else
      false
    end
  end

  # Primary: the unauthenticated-but-rate-limited browser-bootstrap exchange
  # (`POST /api/mcp/browser-bootstrap`, body {"key": …}). Same MCPApiKeys
  # validation as the token endpoint, but NOT gated behind
  # LegacyKeys.mint_enabled? — that flag retires key MINTING; validation is
  # not minting, and the token endpoint answers 410 when the flag is off.
  defp validate_via_bootstrap?(token) do
    case bootstrap_url() do
      url when is_binary(url) and url != "" ->
        post_valid?(url, [{"content-type", "application/json"}], Jason.encode!(%{key: token}))

      _ ->
        false
    end
  end

  # Fallback: the delegated token endpoint (`POST /api/mcp/token`, Bearer
  # header). 2xx = valid; 410/401 (mint disabled / invalid key) = rejected
  # by this path.
  defp validate_via_token_endpoint?(token) do
    case System.get_env("DOC_POINTERS_AUTH_URL") do
      url when is_binary(url) and url != "" ->
        headers = [
          {"authorization", "Bearer " <> token},
          {"content-type", "application/json"}
        ]

        post_valid?(url, headers, Jason.encode!(%{}))

      _ ->
        false
    end
  end

  # Explicit `DOC_POINTERS_AUTH_BOOTSTRAP_URL` wins; otherwise derive the
  # bootstrap route from the token endpoint. Only used when the pattern
  # matches, so a custom validation URL is never probed with a {"key": …} body.
  defp bootstrap_url do
    case System.get_env("DOC_POINTERS_AUTH_BOOTSTRAP_URL") do
      u when is_binary(u) and u != "" ->
        u

      _ ->
        case System.get_env("DOC_POINTERS_AUTH_URL") do
          u when is_binary(u) ->
            derived = String.replace_trailing(u, "/api/mcp/token", "/api/mcp/browser-bootstrap")
            if derived == u, do: nil, else: derived

          _ ->
            nil
        end
    end
  end

  defp post_valid?(url, headers, body) do
    # httpc requires charlist header tuples ({[char], [char]}); binaries fail
    # with {:headers_error, :invalid_field}.
    headers = Enum.map(headers, fn {k, v} -> {String.to_charlist(k), String.to_charlist(v)} end)

    result =
      :httpc.request(
        :post,
        {to_charlist(url), headers, ~c"application/json", body},
        [ssl: verify_ssl()],
        timeout: 5_000,
        recv_timeout: 5_000
      )

    case result do
      {:ok, {{_, status, _}, _, _}} when status in 200..299 -> true
      _ -> false
    end
  catch
    _, _ -> false
  end

  # The hosted instance talks to the platform over HTTPS; honour the standard
  # bypass valve for local/dev stacks behind self-signed certs.
  defp verify_ssl do
    if System.get_env("DOC_POINTERS_AUTH_INSECURE_TLS") in ["1", "true"],
      do: [verify: :verify_none],
      else: []
  end

  defp cache_ttl do
    case System.get_env("DOC_POINTERS_AUTH_CACHE_TTL") do
      nil ->
        @default_cache_ttl

      v ->
        case Integer.parse(v) do
          {n, ""} when n > 0 -> n
          _ -> @default_cache_ttl
        end
    end
  end

  defp ensure_cache! do
    if :ets.whereis(@cache_table) == :undefined do
      :ets.new(@cache_table, [:set, :named_table, :public, read_concurrency: true])
    end

    :ok
  rescue
    ArgumentError -> :ok
  end

  defp now, do: System.system_time(:second)

  # -- shared ---------------------------------------------------------------

  defp extract_token(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token | _] -> String.trim(token)
      _ -> get_req_header(conn, "x-api-key") |> List.first()
    end
  end

  defp unauthorized(conn) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(401, Jason.encode!(%{error: "Authentication required"}))
    |> halt()
  end
end
