# Security

## 1. Cryptographic profile

| Purpose | Algorithm | Notes |
| --- | --- | --- |
| Federation signatures | Ed25519 | JWS (RFC 7515), canonical JSON (RFC 8785) |
| Browser / API session tokens | Ed25519 JWT | short-lived, audience-bound |
| Key agreement (JWE) | X25519 | ephemeral-static per message |
| Key derivation | HKDF-SHA256 | with per-message context |
| Content encryption | AES-256-GCM | JWE compact serialization |
| Hashing | SHA-256 | event hash chain, token hashes |
| Password hashing | Argon2id | tuned per deployment, minimum 19 MiB / t=2 / p=1 |
| Randomness | OS CSPRNG | `crypto.rand` |

The V standard library in 0.5.x provides `crypto.ed25519`, `crypto.x25519`,
`crypto.hkdf`, `crypto.aes` (GCM), `crypto.sha256` and `crypto.argon2`.

## 2. Secret handling

- Passwords: Argon2id, never reversible.
- One-time codes, refresh tokens, peer tokens: random 128-256 bits, stored as
  SHA-256 hashes, single use, with TTL.
- MFA secrets and node private keys: encrypted at rest (AES-256-GCM) with a
  wrapping key from a separate file, environment, or KMS plugin.
- Logging: redact `Authorization`, `Cookie`, `Set-Cookie`, password fields,
  tokens and codes. A deny-list plus a field-name allow-list.

## 3. Session and cookie policy

- Cookies: `HttpOnly`, `Secure` when TLS is used, `SameSite=Lax` (or `Strict`
  for sensitive flows), `__Host-` prefix where possible.
- Rotate the session id on privilege change.
- Absolute and idle timeouts, configurable.
- Refresh token rotation with reuse detection.
- RP sessions are local; no shared session cookies across authorities.

## 4. Token validation checklist (RPs and SDK middleware)

1. Signature valid with a key from the issuer's JWKS (cached, refreshed on
   unknown `kid`).
2. `alg` is the expected algorithm; reject `none` and unexpected algorithms.
3. `iss` equals the configured authority node id.
4. `aud` equals this relying system.
5. `exp` in the future, `iat` not in the future beyond skew, `nbf` if present.
6. `nonce` matches for ID tokens.
7. `jti` not used before for one-time operations.
8. `acr`/`amr` satisfy the local policy (e.g. `aal2` for admins).

## 5. HTTP hardening

- Strict `Content-Type` checks, JSON body size limits.
- Security headers: `Content-Security-Policy`, `X-Content-Type-Options: nosniff`,
  `Referrer-Policy`, `X-Frame-Options`/`frame-ancestors`.
- CORS only for explicitly configured admin/UI origins, never on federation
  endpoints.
- No directory listing; static assets served only from an embedded set.
- Exact redirect URI matching, no wildcards except registered subpaths.

## 6. Federation security

- Peer tokens (scoped, rotated, revoked) authorize the connection.
- Every envelope and every event is signed; TLS is optional.
- JWE for end-to-end confidentiality between peers when configured.
- Source IP is never an authorization input.
- Trust changes produce events and audit records.
- A peer with `limited` trust can only submit revocations and keys.

## 7. Rate limiting and abuse resistance

```toml
[security.rate_limit]
login = "5/min"
otp_verify = "3/5m"
magic_link = "5/15m"
federation = "120/min"
ws_messages = "300/min"
```

- Keyed by IP, user, client and peer.
- Before password hashing and DB writes.
- Temporary lockout with exponential backoff, never a permanent lock.
- Alert and audit on repeated failures.
- Trusted proxies are the only source of `X-Forwarded-For`.

## 8. Audit

Audit events include: login success/failure, MFA changes, password changes,
token revocation, peer add/remove, key rotation, trust bundle changes, plugin
enable/disable, admin actions. Each has actor, target, timestamp, IP, user agent
and outcome. Audit logs are append-only from the application's perspective and
exportable to a SIEM.

## 9. Key management

```sh
idmeshctl ca init --out ./pki
idmeshctl cert issue --name s1 --san ip:10.20.30.40 --san dns:s1.corp.local
idmeshctl key rotate --node idm:s1.corp
idmeshctl trust init --out ./trust
idmeshctl trust sign --node idm:s1.corp --bundle ./trust/bundle.json
idmeshctl trust verify ./trust/bundle.json
```

- Keys live in `/data/keys` (encrypted) or a KMS plugin.
- Rotation with overlap: old key remains valid for verification until peers have
  pulled the new one, then is revoked.
- Backups include keys only if encrypted, and are stored separately from the
  database.

## 10. Backup and recovery

- SQLite online backup (`idmeshctl backup --out ...`) with WAL checkpoint.
- Restore procedure documented and tested in the demo.
- Disaster recovery: a new node can import a trust bundle and rejoin, but
  cannot recover users of a lost authority unless a backup exists.
- Encrypted backups, separate key custody.

## 11. Dependency and build security

- Pin V and library versions; reproducible Docker builds where possible.
- Review updates; no unknown plugins enabled by default.
- Container runs as non-root with a read-only root filesystem where feasible.
