# API reference

The protocol surface of the idmesh family. The authoritative machine-readable
contract is in the [spec repository](https://idmesh-labs.github.io/spec/).

## Authentication API (authority)

Base URL: `http(s)://<authority>`.

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| GET | `/.well-known/identity-node.json` | - | Node metadata and endpoints |
| GET | `/.well-known/openid-configuration` | - | OIDC discovery |
| GET | `/.well-known/webfinger?resource=` | - | Authority of an account |
| GET | `/oauth/authorize` | browser | Start the code flow (PKCE S256) |
| POST | `/oauth/login` | - | Username/password/OTP form |
| POST | `/oauth/magic` | - | Email a magic link |
| GET | `/oauth/magic/verify?token=` | - | Consume the link, continue the request |
| GET/POST | `/oauth/consent` | session cookie | Approve or deny scopes |
| POST | `/oauth/token` | client | code, refresh and device grants |
| GET | `/oauth/jwks.json` | - | Signing keys |
| POST | `/oauth/revoke` | client | Revoke a token (RFC 7009) |
| GET | `/userinfo` | bearer | Claims for an access token |
| GET | `/healthz` `/readyz` | - | Liveness and readiness |

Access tokens are short-lived EdDSA JWTs with an exact `aud`. See
[protocol.md](protocol.md) for claims and validation rules.

## Admin API

Guarded by the bootstrap `X-Admin-Token` (and MFA at the proxy layer when
deployed publicly).

| Method | Path | Purpose |
| --- | --- | --- |
| GET/POST | `/admin/v1/users` | List / create users |
| POST | `/admin/v1/users/{uid}/mfa` | Start TOTP enrollment |
| POST | `/admin/v1/users/{uid}/mfa/verify` | Confirm TOTP |
| GET/POST | `/admin/v1/clients` | List / create relying systems |
| GET/POST | `/admin/v1/peers` | List / add peers |
| POST | `/admin/v1/peers/{node_id}/token` | Issue a peer token |
| POST | `/admin/v1/peers/{node_id}/outbound-token` | Store the peer's token for this node |

## Federation API

Peer token required (`Authorization: Bearer idmp_...`), scoped.

| Method | Path | Scope | Purpose |
| --- | --- | --- | --- |
| GET | `/federation/v1/events?since=&limit=` | `events:read` | Pull the signed event log |
| POST | `/federation/v1/events` | `events:write` | Push one signed event |
| GET | `/federation/v1/stream` | `events:read/write` | WebSocket push stream |
| GET/POST | `/federation/v1/links` | `links:read/write` | Account links |
| GET | `/federation/v1/keys` | `keys:read` | Signing and encryption keys |
| GET | `/federation/v1/revocations` | `events:read` | Revocation bundle |
| POST | `/federation/v1/peer/join` | invitation | Redeem a peer invitation |

## WebSocket envelope

`/federation/v1/stream` carries JSON envelopes (`hello`, `event`, `ack`,
`ping`, `pong`, `error`). Every message in v1 carries the peer token. The
schema is in the [spec](https://github.com/idmesh-labs/spec/blob/main/schemas/ws-envelope.json).

## Relay API

See the [relay documentation](https://idmesh-labs.github.io/relay/).

## SDKs

The same API is wrapped by the [V](https://idmesh-labs.github.io/sdk-v/),
[JS/TS](https://idmesh-labs.github.io/sdk-js/),
[Go](https://idmesh-labs.github.io/sdk-go/) and
[Python](https://idmesh-labs.github.io/sdk-python/) SDKs.
