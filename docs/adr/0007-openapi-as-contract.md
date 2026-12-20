# ADR 0007: OpenAPI is the machine-readable contract for every SDK

- Status: accepted
- Date: 2026-12-20

## Context

Four SDKs (V, JS/TS, Go, Python) must behave identically. Hand-written parallel
clients drift. The protocol also needs a reviewable, testable definition.

## Decision

Maintain OpenAPI 3.1 documents in `idmesh-spec/openapi` as the source of truth
for HTTP endpoints and schemas. SDKs generate their base clients from them and
add a thin ergonomic layer. A shared conformance suite of JSON vectors verifies
all SDKs against the same cases.

## Consequences

- One contract, four implementations, one test corpus.
- The spec must be versioned and reviewed like code.
- Generated code is wrapped, not edited directly.
- WebSocket messages are defined as JSON schemas beside the OpenAPI docs
  (OpenAPI does not describe async streams).
