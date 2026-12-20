# ADR 0004: Opaque node ids and a replicated trust bundle

- Status: accepted
- Date: 2026-12-20

## Context

Internal systems may be reachable only by IP and port, or not reachable at all
from the internet. DNS-based identity (`did:web`) would make internal nodes
second-class. A central directory would recreate the single point of failure we
are avoiding.

## Decision

Node identity is an opaque stable string (`idm:<label>`) independent of address.
Addresses (IP:port, hostname, tunnel URL) are attributes. Discovery uses, in
order: explicit peer configuration, a locally stored signed trust bundle, and
finally `.well-known`/WebFinger when available. Trust bundles are distributed out
of band and refreshed from trusted peers.

## Consequences

- Works on private networks, air-gapped setups and VPNs.
- Administrators must distribute an initial bundle and verify fingerprints out
  of band.
- Address changes never change identity.
- A bundle is a bootstrap anchor, not a runtime central server.
