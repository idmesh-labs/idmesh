# ADR 0002: SQLite as the only storage backend for v1

- Status: accepted
- Date: 2026-12-20

## Context

The first deployments are a handful of authorities with modest user counts,
often on a single server or a branch office. SQLite is in the V standard library
(`db.sqlite`), needs no external service, and supports WAL, transactions and
online backup. VSQL and PostgreSQL were considered.

## Decision

Use SQLite for v1 behind a `Store` interface. Do not ship a VSQL adapter yet.
Keep migrations and the domain layer backend-neutral.

## Consequences

- One-file deployment and trivial backup/restore.
- Single-writer limits; horizontal scaling is done by adding authorities, not
  by scaling one authority's write path.
- A future adapter (VSQL/Postgres) can be added without changing handlers.
- Tests use a temporary SQLite file or `:memory:`.
