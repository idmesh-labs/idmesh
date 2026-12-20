# idmesh

A federated identity mesh: several independent identity authorities that trust
each other explicitly, synchronize over HTTP and WebSocket, and work on private
networks addressable only by IP and port.

There is no central identity provider. Every authority is sovereign over its own
namespace, can issue and verify its own tokens, and exchanges signed events with
the peers it chooses to trust.

**Status: Phase 1 (skeleton).** This repository holds the family map, shared
documentation, deployment assets and the ADRs. The child repositories are
scaffolded; the authority daemon, console and SDKs are implemented in later
phases.

## Design principles

1. **Sovereignty.** Each authority owns a namespace such as `alice@s1.corp`.
   No authority can issue claims for another authority's namespace.
2. **Home authority.** A user's primary credentials live in one authority (their
   home). Other systems federate with it. Any system can be a home, so there are
   many authorities, never one global one.
3. **Explicit, pairwise trust.** A trusts B because an administrator signed that
   decision, not because B was introduced by a third party. Trust does not
   transit by default.
4. **Pull for durable truth, push for freshness.** Keys and event logs converge
   by pull; revocations and notifications also arrive by push. Push is never the
   only source of truth.
5. **Offline tolerance.** A local authority keeps serving its own users without
   the network. Accepting users from a remote home authority is bounded by an
   explicit maximum staleness policy.
6. **Address independence.** A node's identity never contains its IP address or
   DNS name. Addresses are attributes that can change behind NAT, VPNs or
   tunnels.

## Repository family

Each child directory is its own git repository. This parent repository tracks
shared docs, deployment assets and orchestration only.

| Directory | Purpose | Stack |
| --- | --- | --- |
| `idmesh-spec` | Protocol contract, OpenAPI documents, conformance vectors | YAML / Markdown |
| `idmesh-authority` | Independent identity authority daemon + `idmeshctl` | V (veb) |
| `idmesh-console` | Login, account and administration UI | V (veb) + HTML/CSS/JS |
| `idmesh-sdk-v` | SDK for V systems | V |
| `idmesh-sdk-js` | SDK for Node/Deno/browser systems | TypeScript |
| `idmesh-sdk-go` | SDK for Go systems | Go |
| `idmesh-sdk-python` | SDK for Django/Flask/FastAPI systems | Python |
| `idmesh-demo` | Multi-authority test network with fake data | Docker Compose |

The optional relay (NAT traversal for push) is planned for a later phase and is
not a repository yet.

## Documentation

- [Architecture](docs/architecture.md)
- [Protocol](docs/protocol.md)
- [Transport: HTTP, WebSocket, tunnels](docs/transport.md)
- [Trust model](docs/trust-model.md)
- [Threat model](docs/threat-model.md)
- [Security](docs/security.md)
- [Plugin development](docs/plugin-development.md)
- [SDK integration](docs/sdk-integration.md)
- [Deployment](docs/deployment.md)
- [Demo and testing](docs/demo.md)
- Architecture decision records: [docs/adr](docs/adr)

## Quick start

Requires V 0.5.x (or later) and git. Docker is needed only for the demo.

```sh
# Authority skeleton
cd idmesh-authority
v run cmd/idmeshd

# Console skeleton
cd idmesh-console
v run src/main.v
```

The demo mesh and Docker images become runnable in later phases; see
[idmesh-demo](idmesh-demo/README.md).

## License

MIT.
