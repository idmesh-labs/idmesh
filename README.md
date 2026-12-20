# idmesh

A federated identity mesh: several independent identity authorities that trust
each other explicitly, synchronize over HTTP and WebSocket, and work on private
networks addressable only by IP and port.

There is no central identity provider. Every authority is sovereign over its own
namespace, can issue and verify its own tokens, and exchanges signed events with
the peers it chooses to trust.

**Status: working core.** The V authority implements OAuth2 code + PKCE with
consent, sessions, password + TOTP (with enrollment), magic links, rate
limiting, refresh rotation, an admin API, account links, JWE end-to-end
encryption, a signed federation log with peer tokens, WebSocket push in both
directions, a pull/push sync worker, and a notifier/auth plugin host with
console, SMTP, SMS, webhook and HTTP auth plugins. The console and the four
SDKs (V, JS/TS, Go, Python) are implemented and tested.

Still open: endpoint-level OpenAPI conformance. The daemon serves HTTPS
directly (`tls_cert`/`tls_key`) or behind Caddy/Nginx, whose configs ship here,
and all four SDKs run the shared token-validation conformance corpus from
`idmesh-spec`. The
authority and console Docker images have been built and smoke-tested together
(console container calling the authority container); the demo's mail and SMS
base images still need registry access.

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
| `idmesh-relay` | Optional NAT-traversal relay for signed envelopes | V (veb) |

The optional relay (NAT traversal for push) lives in `idmesh-relay`.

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

Requires V 0.5.x (or later) and git. Docker is needed for the demo.

```sh
# Authority (needs an admin token)
cd idmesh-authority
export IDMESH_ADMIN_TOKEN=change-me       # PowerShell: $env:IDMESH_ADMIN_TOKEN = 'change-me'
v run cmd/idmeshd

# Console (another shell)
cd idmesh-console
v run src/main.v

# Demo mesh
cd idmesh-demo
docker compose up --build
```

See each project's README for details; the demo is in
[idmesh-demo](idmesh-demo/README.md).

## License

MIT.
