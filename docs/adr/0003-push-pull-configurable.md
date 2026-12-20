# ADR 0003: Push and pull are both supported, configurable per peer

- Status: accepted
- Date: 2026-12-20

## Context

Push gives low latency but can be lost, blocked by NAT, or fail silently. Pull
converges reliably but is slow. Networks differ: some nodes can accept inbound
connections, others only dial out, some are offline for days.

## Decision

Support `pull`, `push` and `both` per peer, with `both` as the default.
WebSocket is the default push transport; HTTP push and relay inbox are
alternatives. Push only announces signed events; pull remains the recovery and
verification path.

## Consequences

- A lost push is repaired by the next pull.
- Nodes behind NAT configure `ws_dial` or use a relay.
- More configuration surface, but documented defaults keep it simple.
- Delivery is at-least-once; event processing must be idempotent.
