# Protocol

This document is the human-readable contract. The machine-readable contract is
in `idmesh-spec/openapi/`.

## 1. Names and identifiers

- **FQID**: `local@authority` e.g. `alice@s1.corp`.
- **Node id**: an opaque, stable string, `idm:<label>`. It is not a URL and does
  not contain an IP address or a DNS name.
- **Account link**: an optional, mutually signed association between two FQIDs.

Identifiers are compared case-insensitively for the domain part and
case-sensitively for the local part, after Unicode normalization (NFC) of the
local part.

## 2. Discovery

All endpoints are optional except `authorize` and `token` for nodes that accept
logins.

```http
GET https://s1.corp/.well-known/identity-node.json
GET https://s1.corp/.well-known/openid-configuration
GET https://s1.corp/.well-known/webfinger?resource=acct:alice@s1.corp
```

```json
{
  "node_id": "idm:s1.corp",
  "display_name": "Sales authority",
  "keys": [
    {
      "kid": "s1-2026-01",
      "alg": "EdDSA",
      "use": "sig",
      "jwk": { "kty": "OKP", "crv": "Ed25519", "x": "..." }
    }
  ],
  "endpoints": {
    "authorize": "https://s1.corp/oauth/authorize",
    "token": "https://s1.corp/oauth/token",
    "jwks": "https://s1.corp/oauth/jwks.json",
    "events": "https://s1.corp/federation/v1/events",
    "stream": "wss://s1.corp/federation/v1/stream",
    "links": "https://s1.corp/federation/v1/links"
  },
  "max_staleness_seconds": 86400
}
```

When DNS is unavailable, the same document is read from the peer configuration
or the trust bundle instead of over the network.

## 3. Authentication (OAuth 2.1 / OIDC profile)

### 3.1 Browser login

1. The RP redirects to the home authority with `client_id`, `redirect_uri`,
   `response_type=code`, `scope`, `state`, `nonce`, `code_challenge` (S256),
   `code_challenge_method=S256`, optionally `acr_values` and `prompt`.
2. The authority authenticates the user (first factor, then MFA if required),
   optionally shows consent, and redirects back with `code` and `state`.
3. The RP exchanges the code at `/oauth/token` with its client authentication
   and `code_verifier` (PKCE is mandatory for public clients).
4. The authority returns a short-lived signed access token, an ID token and a
   rotating refresh token.

Authorization code lifetime: 60 seconds, one use only.

### 3.2 Access token

JWT, signed EdDSA, lifetime 5-15 minutes.

```json
{
  "iss": "idm:s1.corp",
  "sub": "alice@s1.corp",
  "aud": "s2.corp",
  "exp": 1766000600,
  "iat": 1766000000,
  "jti": "01J...",
  "nonce": "n-0S6...",
  "acr": "aal2",
  "amr": ["pwd", "otp"],
  "link": ["alice@s2.corp"]
}
```

Validation on the RP: signature via the authority's JWKS, `iss` exactly the
configured authority, `aud` exactly the RP, `exp`/`iat` with clock skew at most
5 minutes, `nonce` for ID tokens, `jti` not replayed for one-time operations.

### 3.3 Device and local apps

- RFC 8628 device authorization grant (`/oauth/device_authorization`), or
- QR / short code approved from an already authenticated device.

### 3.4 Token exchange

Service-to-service calls use RFC 8693 token exchange (`/oauth/token` with
`grant_type=urn:ietf:params:oauth:grant-type:token-exchange`), or the target
service accepts the assertion directly when `aud` names it.

### 3.5 Refresh tokens

Opaque, stored hashed, rotated on every use. Reuse of a rotated token revokes
the whole token family and produces an audit event.

### 3.6 Logout and revocation

- RP session logout is local.
- Authority logout clears its own cookie session.
- `/oauth/revoke` (RFC 7009) revokes refresh tokens and access tokens by `jti`.
- Back-channel logout notifications are signed and best effort.

## 4. Federation event log

Each authority appends signed events to its own hash-chained log.

```json
{
  "seq": 42,
  "prev": "sha256:...",
  "type": "account.link",
  "issuer": "idm:s1.corp",
  "iat": "2026-12-20T10:00:00Z",
  "payload": { "a": "alice@s1.corp", "b": "alice@s2.corp" },
  "sig": "base64url(JWS)"
}
```

Canonicalization: RFC 8785 (JCS). Hash: SHA-256 over the canonical event without
`sig`.

### Event types

| Type | Purpose | Visibility |
| --- | --- | --- |
| `key.rotate` | New signing/encryption keys | all trusted peers |
| `peer.add` / `peer.remove` | Trust changes | all trusted peers |
| `account.link` / `account.unlink` | Link two FQIDs | the two peers, plus `peers` scope |
| `credential.revoke` | Revoke a credential or session family | all trusted peers |
| `user.disable` | Disable an account | all trusted peers |
| `node.config` | Non-secret node policy changes | all trusted peers |

User directory data (names, emails) is not replicated. Peers exchange only the
minimum needed for links and revocation.

## 5. Synchronization

Per peer, the admin chooses `pull`, `push` or `both` (default `both`).

| Mode | Behaviour |
| --- | --- |
| `pull` | Periodic anti-entropy: `GET /federation/v1/events?since=N` |
| `push` | Signed notifications over WebSocket (default) or HTTP |
| `both` | Push for freshness, periodic pull for recovery |

Rules:

- A push is an announcement, never the only data path. On receipt the peer
  either applies the embedded signed event or pulls the missing range.
- Delivery is at-least-once and processing is idempotent (`issuer` + `seq`).
- Each node replicates only logs of peers it explicitly trusts. No automatic
  forwarding, unless an admin enables it with a hop limit.
- Gaps are detected by `seq` and `prev` hash; a gap triggers a pull.
- Conflict resolution is unnecessary for namespaces: each authority writes only
  its own log. Links are additive and can be unlinked.

## 6. Revocation and staleness

- Short token lifetimes provide natural revocation.
- A signed **revocation bundle** with an `issued_at` timestamp is pulled
  periodically and carried in the trust bundle.
- An urgent push (`credential.revoke`) reaches online peers immediately.
- Policy when a peer has been unreachable longer than `max_staleness`:
  - ordinary operations: continue with the last known state,
  - sensitive operations: fail closed,
  - existing sessions: step down to lower assurance.

## 7. Account links

```json
{
  "type": "account.link",
  "a": "alice@s1.corp",
  "b": "alice@s2.corp",
  "iat": "...",
  "sig_a": "...",
  "sig_b": "..."
}
```

Both sides must sign, proving control of both accounts. Links do not transit by
default (A↔B and B↔C does not imply A↔C). Links can be removed with
`account.unlink`, and both logs record the change.

## 8. Peer authentication

Peers connect with a **peer token**, not a user credential.

- Invitation: `idmeshctl peer invite` creates a short-lived, single-use token.
- Join: the other node calls the join endpoint with the invitation and its node
  metadata.
- Approval: the inviting admin approves the peer (or the invitation's scopes
  auto-approve), and a long-lived scoped credential is issued.
- Scopes: `events:read`, `events:write`, `links:read`, `links:write`,
  `keys:read`, `relay:use`.
- Rotation with an overlap window; instant revocation.

The token grants connection permission only. Message authenticity comes from the
node's Ed25519 signature, so a leaked token cannot forge events.

## 9. Error model

All errors are JSON:

```json
{ "error": "invalid_grant", "error_description": "code expired", "trace_id": "..." }
```

OAuth endpoints use the standard error codes. Federation endpoints use
`unauthorized`, `forbidden`, `not_found`, `conflict`, `rate_limited`,
`unsupported`, `internal`.

## 10. Versioning

- The protocol version is in every URL (`/federation/v1/...`) and in the event
  envelope (`v`).
- Additive fields are allowed in minor versions.
- Nodes advertise supported versions in their discovery document and event
  envelopes; mismatches fail loudly, never silently.
