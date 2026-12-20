# ADR 0006: One git repository per project, plus a parent coordination repo

- Status: accepted
- Date: 2026-12-20

## Context

The family has projects in different languages, with different release cadences
and possibly different owners. A single monorepo would couple their histories; a
plain folder without a parent repo would lose the shared docs and orchestration.

## Decision

Each child project is its own git repository. The parent `idmesh` directory is
also a git repository that tracks shared documentation, deployment assets,
`repos.toml` and orchestration, and ignores the child directories in
`.gitignore`.

## Consequences

- Independent history, CI and access control per project.
- The parent does not pin child versions (no submodules yet). `repos.toml`
  documents the family; version pinning can be added later with submodules or a
  lock file if needed.
- Developers clone the parent plus the children they need.
