# idmesh documentation

This repository is the family map of the idmesh project: shared documentation,
deployment assets, architecture decision records and cross-project scripts. The
child projects are independent git repositories (see `repos.toml`).

- [API reference](api.md) - the protocol surface at a glance
- [Repository README](https://github.com/idmesh-labs/idmesh/blob/main/README.md)

## Architecture and protocol

- [Architecture](architecture.md) - components, modes, identity model, storage
- [Protocol](protocol.md) - naming, discovery, OAuth2/OIDC, event log, links
- [Transport](transport.md) - HTTP, WebSocket, tunnels, TLS, rate limits
- [Trust model](trust-model.md) - explicit pairwise trust, bundles, keys
- [Threat model](threat-model.md) - adversaries, threats, mitigations
- [Security](security.md) - crypto profile, secrets, token validation, audit

## Building with idmesh

- [Plugin development](plugin-development.md)
- [SDK integration](sdk-integration.md)
- [Deployment](deployment.md) - Docker, proxies, VPNs, backup, hardening
- [Demo and testing](demo.md)

## Decision records

[`adr/`](adr) holds the architecture decisions: V for the authority, SQLite,
configurable push/pull, opaque node ids and trust bundles, plugin contracts,
the git layout, OpenAPI as contract, peer tokens and crypto layers, rate limits.

## Scripts

- `scripts/api_conformance.ps1` - 28 endpoint checks against a live authority
- `scripts/ws_probe.v` - WebSocket hello probe used by the harness

## Family

[idmesh-labs](https://github.com/idmesh-labs): `spec`, `authority`, `console`,
`relay`, `demo`, `sdk-v`, `sdk-js`, `sdk-go`, `sdk-python`.
