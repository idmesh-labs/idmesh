# ADR 0001: Implement the authority in V with veb

- Status: accepted
- Date: 2026-12-20

## Context

The authority is a networked daemon that must run on Linux and Windows, be
deployable as a small container, and be maintainable by a V team. The existing
environment is a V 0.5.x checkout with veb, SQLite, Ed25519, X25519, AES-GCM,
HKDF and Argon2 available.

## Decision

Implement the authority daemon (`idmeshd`) and the control CLI (`idmeshctl`) in
V, with veb as the HTTP layer and the V standard library for crypto and SQLite.

## Consequences

- One language for the authority, the V SDK and the tooling.
- Small static-ish binaries and simple Docker images.
- The team must track V weekly releases; features are pinned per Dockerfile.
- SDKs for other languages communicate only over the documented HTTP contract,
  so they are unaffected by V internals.
