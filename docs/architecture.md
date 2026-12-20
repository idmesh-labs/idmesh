# Architecture

## 1. Overview

idmesh is a federation of independent identity authorities. Each authority is a
node that:

- owns a namespace (`alice@s1.corp`) and the users in it,
- authenticates its users and issues short-lived signed tokens,
- keeps an append-only, hash-chained event log of identity changes,
- exchanges events with explicitly trusted peers over HTTP and WebSocket,
- can also act as a relying party (RP) and accept logins from other homes.

Every node can be deployed standalone, embedded as a library inside an existing
system, or run next to one as a sidecar. The protocol on the wire is the same in
all three cases.

## 2. Roles and deployment modes

| Mode | Can authenticate users? | User store | Business data | Typical use |
| --- | --- | --- | --- | --- |
| `authority` | yes | its own | no | Pure identity provider ("only a reference") |
| `system` | only for its own users (optional) | the host system's DB | yes | Existing system + embedded idmesh |
| `hybrid` | yes | its own | yes | All-in-one |
| `relay` | no | no | no | Carries signed push envelopes between NATed peers (later phase) |

The modes share one binary (`idmeshd`) and one config file format.

### Embedded vs standalone

- **Library / in-process** (V SDK): fastest, for systems whose code we control.
- **Sidecar**: a small `idmeshd` process next to a system that cannot be changed.
- **Standalone authority**: for legacy systems that only support redirects or a
  simple HTTP API.

## 3. Node diagram

```
┌────────────────────────── idmesh-authority ──────────────────────────┐
│  HTTP API (veb)                                                       │
│   ├─ OAuth2 / OIDC     /oauth/authorize /oauth/token /oauth/jwks       │
│   ├─ Auth engine      ──► plugin host ──► auth methods / MFA          │
│   ├─ Session manager  ──► cookies, refresh tokens, logout             │
│   ├─ Federation       ──► event log, peers, trust bundle, WS stream   │
│   ├─ Admin API        ──► users, clients, peers, plugins, audit       │
│   └─ Health / metrics ──► /healthz /readyz /metrics                   │
│                                                                       │
│  Notifier (plugin)  ──► SMTP / SMS gateway / webhook / console sink    │
│  Key manager        ──► Ed25519 signing keys, X25519 encryption keys   │
│  Storage            ──► Store interface ──► SQLite                     │
│  Console (separate repo) ──► Admin API + login pages                  │
└───────────────────────────────────────────────────────────────────────┘
```

## 4. Identity model

| Concept | Form | Owner |
| --- | --- | --- |
| Local id | opaque `uid` in the authority DB | the authority |
| Fully qualified id (FQID) | `alice@s1.corp` | the issuing authority |
| Node id | `idm:s1.corp` (opaque string) | the authority |
| Account link | a two-signature record between two FQIDs | both authorities |
| Global attribute | e.g. a verified email address | whoever can prove it |

A user does **not** get one global name. `alice@s1.corp` and `alice@s2.corp` are
independent identities that can be linked later. This removes name conflicts by
construction: an authority can only speak for its own namespace.

## 5. Storage

Phase 1 uses SQLite only (`db.sqlite` from the V standard library). The code
depends on a `Store` interface, not on SQLite directly, so another adapter can be
added later without touching the domain code.

```v
pub interface Store {
mut:
	create_user(u User) !User
	find_by_fqid(fqid string) !User
	append_event(e Event) !Event
	events_since(cursor u64, limit int) ![]Event
	// ...
}
```

SQLite settings: WAL journal, foreign keys on, busy timeout, numbered migrations,
online backup.

### Main tables

| Table | Contents |
| --- | --- |
| `users` | id, fqid, status, display name, timestamps |
| `identifiers` | email / phone, value, verified flag |
| `credentials` | type (password, passkey, LDAP, ...), hash, metadata |
| `mfa_factors` | encrypted TOTP secrets, email / SMS factors, recovery codes |
| `sessions` | session id, user, `acr`, `amr`, `auth_time`, expiry, revoked |
| `auth_requests` | state, nonce, PKCE challenge, redirect URI, status |
| `codes` | hashed one-time codes (authorize, device, magic link, OTP) + TTL |
| `clients` | relying systems: id, redirect URIs, scopes, MFA policy |
| `peers` | node id, endpoints, trust level, sync mode, cursor, health |
| `peer_tokens` | hashed connection tokens, scopes, expiry, last used |
| `keys` | key id, algorithm, public key, encrypted private key, rotation history |
| `events` | seq, type, issuer, payload, previous hash, hash, signature |
| `links` | two FQIDs, both signatures, status |
| `trust_bundles` | version, content, signatures, applied at |
| `outbox` | pending pushes and notifications with retry counters |
| `audit_log` | security and admin events, separate from the federation log |

No plaintext secret is stored: passwords use Argon2id, codes and tokens are
stored hashed, and private keys are encrypted at rest with a key from a separate
volume or file.

## 6. Data flows

### Login (browser)

```
user ──► RP (s2) ── redirect ──► home authority (s1)
                                   │ authenticate + MFA
       ◄── one-time code ──────────┘
RP ── code + PKCE ──► s1 /oauth/token ──► signed access token (aud=s2)
RP validates the signature with s1's JWKS, then creates its own local session.
```

There is no shared session: each system keeps its own session, derived from a
verified token.

### Federation sync

```
s1 event log ──(push: JWS notification over WS)──► s2
s1 event log ◄─(pull: GET events?since=N)────────── s2
```

Push carries freshness, pull carries truth. See [protocol.md](protocol.md) and
[transport.md](transport.md).

## 7. Trust and discovery

There is no runtime central server. Discovery order:

1. Explicit peer configuration (IP:port, hostname, tunnel URL).
2. A locally stored **trust bundle**: a signed file listing node ids, endpoints,
   signing keys, validity windows and a revocation snapshot.
3. `.well-known` / WebFinger, only when DNS and HTTP reachability exist.

The trust bundle is replicated out of band (shared drive, configuration
management, or from another trusted peer). This is what makes IP-only and
air-gapped networks first-class.

## 8. Crypto layers

| Layer | Default | Purpose |
| --- | --- | --- |
| TLS | `off` on trusted networks, `internal` or `acme` otherwise | Transport confidentiality |
| JWS | always | Message authenticity and integrity (Ed25519) |
| JWE | optional (`app_encryption = "jwe"`) | End-to-end content confidentiality |

Available in V 0.5.x: `crypto.ed25519`, `crypto.x25519`, `crypto.hkdf`,
`crypto.aes` (GCM), `crypto.sha256`, `crypto.argon2`. The JWE profile is
X25519 + HKDF-SHA256 + AES-256-GCM.

## 9. Extensibility

- **Auth methods** and **notifiers** are plugins behind interfaces.
- Built-in plugins are compiled in and toggled by config.
- Third-party plugins can run out of process over an HTTP contract, so they can
  be written in any language and deployed separately.
- See [plugin-development.md](plugin-development.md).

## 10. Observability

Structured JSON logs, Prometheus metrics, `/healthz` (process alive) and
`/readyz` (storage reachable, config valid). Audit events are written to the
database and can be forwarded to the organization's SIEM.

## 11. Non-goals

- A single global user directory.
- Blockchain-style global consensus. Each authority is sovereign in its own
  namespace, so a local hash-chained log is enough.
- Replacing business authorisation in host systems; idmesh answers *who*, host
  systems answer *what they may do*.
