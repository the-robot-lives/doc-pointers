# DEPLOY.md — hosted doc-pointers MCP (doc-pointers.agentonomi.com)

Hosted, authenticated HTTP MCP for agentonomi.com users. Reads the SAME
agentonomi MCP API keys / minted MCP JWTs as every other agentonomi surface:
`DocPointers.MCP.Auth` (lib/doc_pointers/mcp/auth.ex) forwards the presented
`Authorization: Bearer <token>` to `DOC_POINTERS_AUTH_URL`
(`POST /api/mcp/token` on agentonomi.com) and caches the verdict for 300s.
No second credential system; unauthenticated requests get 401 JSON.
Loopback/dev behaviour is unchanged (auth off unless the env is set).

## Layout

```
Dockerfile                       elixir:1.18-alpine builder + erlang:28 runtime
helm/doc-pointers/               vendored chart (values, deployment, service, ingress, InfisicalSecret)
lib/doc_pointers/mcp/auth.ex     delegated/static bearer auth + 401
lib/doc_pointers/mcp/http_plug.ex auth + /health + MCP plug composition
```

Hosted posture: **read-only** (writes off — no `DOC_POINTERS_MCP_WRITES`),
store seeded via the `pointersConfigMap` value (optional, mounted at
`/data/.meta`).

## Release legs (in order)

1. **CI image build** — a GitHub Actions workflow in this repo builds
   `ops.noizu.com/doc-pointers/app:sha-<sha>` and (once on `main`) commits the
   `image.tag` bump in `helm/doc-pointers/values.yaml`. Until the workflow
   exists, build + push manually:
   `docker build -t ops.noizu.com/doc-pointers/app:sha-$(git rev-parse --short HEAD) . && docker push ...`
2. **Secrets** — in Infisical (project `k8-infra`, env `prod`, path
   `/apps/doc-pointers`) set:
   - `DOC_POINTERS_AUTH_URL=https://agentonomi.com/api/mcp/token`
   - optional `DOC_POINTERS_AUTH_CACHE_TTL` (seconds, default 300)
   Never put token values here unless running static mode.
3. **ArgoCD registration** (manual, NOT done by agents) — apply this to the
   monorepo `argocd/apps/` (namespace `infra`) on the release leg:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: doc-pointers
  namespace: infra
  finalizers:
    - resources-finalizer.argocd.argoproj.io
spec:
  project: default
  source:
    repoURL: git@github.com:the-robot-lives/doc-pointers.git
    targetRevision: main
    path: helm/doc-pointers
    helm:
      releaseName: doc-pointers
  destination:
    server: https://kubernetes.default.svc
    namespace: apps
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    retry:
      limit: 8
      backoff:
        duration: 30s
        factor: 2
        maxDuration: 10m
```

4. **DNS / Cloudflare (follow-up, zone files are monorepo-owned)** — add an
   A/CNAME record for `doc-pointers.agentonomi.com` to the zone
   `terraform/cloudflare/zones/agentonomi.com` (same pattern as the other
   `<app>.agentonomi.com` records) and open the path in the Cloudflare
   ruleset if the zone proxies subdomains selectively. NOT EDITED by the
   hosted-lane agent — owner applies the zone change.
5. **Verify** (after ArgoCD sync + cert issuance):

```bash
gh-wait deploy doc-pointers --namespace apps            # pod image confirm
curl -s https://doc-pointers.agentonomi.com/health      # → ok (no auth)
# 401 expected without a key:
curl -s -X POST https://doc-pointers.agentonomi.com/ -H 'content-type: application/json' -d '{"jsonrpc":"2.0","method":"initialize","id":1}'
# 200 with a real MCP API key / minted JWT:
curl -s -X POST https://doc-pointers.agentonomi.com/ -H "authorization: Bearer $KEY" ...
```

## Plugin wiring (what the agentonomi plugin ships in .mcp.json)

```json
{
  "mcpServers": {
    "doc-pointers": {
      "type": "http",
      "url": "https://doc-pointers.agentonomi.com/",
      "headers": { "Authorization": "Bearer ${AGENTONOMI_DOCS_MCP_KEY}" }
    }
  }
}
```

One credential set: the same agentonomi MCP API key the plugin bootstrap
already configures for tobor/voice/memory/pubsub; `AGENTONOMI_DOCS_MCP_KEY`
(or the shared `AGENTONOMI_MCP_KEY`) is injected by the plugin's mcp-setup
command from `GET /api/v1/auth/mcp/config`.

## Local/dev

Unchanged: loopback HTTP on 127.0.0.1:4242 with no auth (mode `open`), stdio
via `mix doc_pointers.mcp.stdio` preferred.
