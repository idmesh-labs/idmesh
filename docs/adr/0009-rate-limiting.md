# ADR 0009: Layered rate limiting with temporary lockout

- Status: accepted
- Date: 2026-12-20

## Context

Login, OTP, magic links, invitations and federation endpoints are brute-force and
flood targets. A single global limit either protects nothing or blocks everyone.

## Decision

Apply limits per IP, user, client, peer and endpoint, before expensive work
(password hashing, database writes, notification sending). Stricter limits for
credential and invitation endpoints. Use temporary lockout with exponential
backoff and audit records, never permanent locks. Honour forwarding headers only
from configured trusted proxies.

## Consequences

- Abuse is slowed without permanently locking users out.
- Configurable per deployment; defaults documented.
- Requires accurate client IP handling behind proxies.
- Distributed deployments would need a shared counter store later; SQLite is
  enough for a single authority.
