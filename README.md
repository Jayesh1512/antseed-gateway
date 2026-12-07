# antseed-gateway (container image)

Containerized [Antseed API-key gateway](https://antseed.com/docs/gateway/server/),
for deployment through Coolify (or plain `docker`).

The upstream installer runs the gateway as two systemd services
(`antseed-buyer` and `antseed-gateway`) on a host. This image runs the same two
processes under one supervisor inside one unprivileged container.

```
antseed buyer start --port 8377      # talks to the P2P network, holds the wallets
antseed gateway start --no-buyer     # API keys + console, proxies to the buyer
```

## Contents

| File            | Purpose |
|-----------------|---------|
| `Dockerfile`    | Node 24 + pinned `@antseed/cli`, runs as uid 10001 |
| `entrypoint.sh` | Starts the buyer, waits for it, then execs the gateway |
| `docker-compose.yml` | Local/standalone run with a named volume |

## Ports

| Port | What |
|------|------|
| 8379 | Gateway `/v1/*` + console `/console` (publish this one) |
| 8377 | Buyer proxy, loopback only — never publish it |

## State

Everything lives in `/var/lib/antseed` (wallets, keys, members, usage). Bind a
persistent volume there or the gateway loses its identity and its funded wallet
on every redeploy.

## Environment

| Variable | Default | Meaning |
|----------|---------|---------|
| `ANTSEED_GATEWAY_PORT` | `8379` | Gateway listen port |
| `ANTSEED_GATEWAY_HOST` | `0.0.0.0` | Gateway listen address |
| `ANTSEED_BUYER_PORT` | `8377` | Buyer proxy port (internal) |
| `ANTSEED_GATEWAY_PUBLIC_URL` | unset | Public https origin; makes the console and passkey sign-in work behind a proxy |
| `ANTSEED_PASSPHRASE` | unset | ≥12 chars; encrypts wallet keys at rest (`antseed buyer identity protect --all`) |
| `ANTSEED_X402_FACILITATOR_URL` | unset | x402 top-ups |
| `ANTSEED_OIDC_ISSUER` / `ANTSEED_OIDC_CLIENT_ID` / `ANTSEED_OIDC_CLIENT_SECRET` | unset | Console single sign-on |

## After the first start

```bash
# claim the console (single use, valid 1 h)
docker exec <container> antseed gateway console-link

# create the first API key (shown once)
docker exec <container> antseed gateway key create --label admin --json

# sanity checks
curl -i <public-url>/v1/models              # 401 invalid_api_key without a key
curl -i -H "Authorization: Bearer <key>" <public-url>/v1/models
```

Every `/v1/models` call without a key returning `401 authentication_error` and
`/console` returning `200` means the gateway is up; `/v1/models` with a valid
key returning a model list means the buyer found sellers.

## Health check

The gateway answers `200` on `/healthz`.

## Upgrading

Bump `ANTSEED_CLI_VERSION` in the `Dockerfile` (the build pins an exact version
so a rebuild cannot silently change behaviour) and redeploy. State survives it.
