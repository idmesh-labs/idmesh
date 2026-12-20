# ADR 0008: Peer tokens for connection auth, JWS always, TLS/JWE optional

- Status: accepted
- Date: 2026-12-20

## Context

Internal nodes may have no public DNS or valid certificate, yet must connect
securely. Source IP is not a trustworthy identity. Some networks are already
protected by VPNs; others need transport encryption. Some event payloads are
sensitive even to a TLS terminator.

## Decision

1. Peers authenticate with scoped, rotatable, revocable **peer tokens**.
2. Every federation message is signed with Ed25519 (**JWS always**).
3. TLS is configured per deployment (`off`, `internal`, `acme`, `files`).
4. End-to-end content encryption (**JWE**, X25519 + HKDF-SHA256 + AES-256-GCM)
   is optional and configurable.

## Consequences

- Identity does not depend on IP, DNS or certificates.
- A leaked peer token cannot forge signed events.
- TLS protects the path; JWE protects content from proxies and relays.
- More config options, documented with safe defaults.
