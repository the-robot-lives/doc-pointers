# doc-pointers hosted MCP image.
# Read-only by default: writes stay off unless DOC_POINTERS_MCP_WRITES=1,
# and the pod runs with the pointers store seeded from a ConfigMap.
FROM elixir:1.18.4-otp-28-alpine AS builder

WORKDIR /app
ENV MIX_ENV=prod

RUN mix local.rebar --force && mix local.hex --force

COPY mix.exs mix.lock ./
RUN mix deps.get

COPY lib lib
RUN mix compile

FROM erlang:28-alpine

# Library-style app (no mix release); ship the prod _build + deps and run the
# Mix task directly. DOC_POINTERS_ROOT defaults to /data (store mount).
WORKDIR /app
COPY --from=builder /app/deps deps
COPY --from=builder /app/_build/prod _build/prod
COPY mix.exs mix.lock ./
COPY lib lib

ENV MIX_ENV=prod \
    DOC_POINTERS_ROOT=/data \
    DOC_POINTERS_PORT=4242

EXPOSE 4242
CMD ["mix", "doc_pointers.mcp.server"]
