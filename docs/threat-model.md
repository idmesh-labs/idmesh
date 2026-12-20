# Threat model

## 1. Assets

- User credentials, MFA secrets, recovery codes.
- Sessions, refresh tokens, authorization codes.
- Node signing and encryption private keys.
- Peer tokens and trust configuration.
- Federation event logs and audit logs.
- Personal data (identifiers, profile attributes).

## 2. Adversaries

| Adversary | Capability |
| --- | --- |
| Network attacker | Sniff, modify or replay traffic on the path |
| Phisher | Steal credentials or codes from users |
| Malicious peer | Runs a compromised authority in the mesh |
| Malicious user | Legitimate account, tries to escalate or impersonate |
| Insider admin | Has legitimate administrative access |
| Malware on endpoint | Controls a user's browser or device |
| DoS attacker | Floods login, federation or WebSocket endpoints |

## 3. Threats and mitigations

| # | Threat | Mitigation |
| --- | --- | --- |
| T1 | Stolen password | MFA (TOTP, OTP, WebAuthn), rate limits, lockout with backoff, audit |
| T2 | Phishing of authorization codes | PKCE, exact redirect URI matching, `state`, `nonce`, short code lifetime |
| T3 | Token replay | Short lifetimes, `aud`/`iss`/`exp` checks, `jti` tracking for one-time operations, nonce |
| T4 | MITM on an IP-only network | JWS signatures always; TLS `internal` with IP SAN when needed; peer fingerprints verified out of band |
| T5 | Malicious peer forging events | Ed25519 signatures per node, hash-chained logs, namespace separation, explicit trust |
| T6 | Malicious peer reading private data | Scoped event visibility, no directory replication, trust levels, JWE |
| T7 | Compromised node key | Revocation bundle, push revocation, key rotation, trust removal |
| T8 | Stolen database file | Hashed passwords (Argon2id), hashed codes/tokens, encrypted MFA secrets and private keys |
| T9 | Replay of federation messages | `msg_id`, `seq`, `prev` hash, idempotent processing, freshness window |
| T10 | DoS via login or federation flood | Rate limits per IP/user/client/peer, body and WS message size limits, timeouts, circuit breaker |
| T11 | Malicious plugin | Plugins run with least privilege; out-of-process plugins get a scoped HTTP contract and their own container; admin approval to enable |
| T12 | WebSocket hijacking | Peer token + signed envelopes; no cookie auth on the federation stream |
| T13 | Insider admin abuse | Audit log, separation of duties (optional approval flows), backups, least privilege |
| T14 | Open redirect | Strict redirect URI allow-list per client |
| T15 | Session fixation | New session id after login, `HttpOnly`, `Secure`, `SameSite` cookies |
| T16 | CSRF | SameSite cookies plus CSRF tokens on browser forms |
| T17 | Data loss | SQLite backup, event log replication to peers, documented restore |

## 4. Security invariants

1. A node never accepts a claim for a namespace it does not own from a peer.
2. A message is accepted only after signature verification against a trusted,
   non-revoked key.
3. Push never bypasses pull verification.
4. A token is accepted only for the exact audience and issuer configured.
5. Secrets are never logged; tokens and codes are stored hashed.
6. Rate limits apply before expensive work (password hashing, DB writes).
7. Every privileged action produces an audit record.

## 5. Out of scope

- A fully compromised host (attacker with root): they can read memory and keys.
- Browser or OS zero-days.
- Coercion of administrators.
- Denial of service by cutting all network links (offline design limits impact,
  but does not prevent it).
- Global identity uniqueness.

## 6. Assumptions

- Administrators verify peer fingerprints through a second channel.
- Hosts have correct time within a few minutes, or clock skew is bounded by
  config (`±5 min` by default).
- Backups and key material are stored separately.
