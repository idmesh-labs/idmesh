# Deployment

## 1. Components

| Component | Image | Port | Dockerfile |
| --- | --- | --- | --- |
| Authority daemon | `idmesh/authority` | 8080 | `idmesh-authority/Dockerfile` |
| Console UI | `idmesh/console` | 8081 | `idmesh-console/Dockerfile` |
| Demo authorities | `idmesh/demo-*` | 8082-8084 | `idmesh-demo` |

## 2. Single authority with Docker

```sh
docker build -t idmesh/authority ./idmesh-authority
docker run -d --name idmesh \
  -p 8080:8080 \
  -v idmesh-data:/data \
  -e IDMESH_NODE_ID=idm:s1.corp \
  -e IDMESH_MODE=authority \
  idmesh/authority
```

`docker-compose.yml` in this repository builds the authority and the console
together. The demo mesh is in `idmesh-demo`.

The Dockerfiles pin the V release with `V_VERSION` and accept `BASE_IMAGE`, so
an offline or mirrored environment can build without Docker Hub:

```sh
docker build \
  --build-arg BASE_IMAGE=docker.arvancloud.ir/library/ubuntu:24.04 \
  --build-arg V_VERSION=weekly.2026.50 \
  -t idmesh/authority ./idmesh-authority
```

## 3. Addresses and networks

- `listen` is the bind address; `advertise_url` is what peers should use.
- Valid peer endpoints: `http://10.20.30.40:8080`, `https://s2.corp.local`,
  `wss://10.20.30.41:8443`, tunnel URLs.
- If TLS is used with an IP, include an IP SAN in the certificate.
- Set `trusted_proxies` when behind Caddy, Nginx or a tunnel.

```toml
[node]
id = "idm:s1.corp"
listen = "0.0.0.0:8080"
advertise_url = "http://10.20.30.40:8080"
trusted_proxies = ["10.0.0.0/8", "127.0.0.1"]
```

## 4. TLS choices

| Situation | `tls.mode` | Proxy |
| --- | --- | --- |
| Trusted LAN / VPN | `off` | none or plain HTTP proxy |
| Internal CA | `internal` | Caddy internal or Nginx with internal cert |
| Public domain | `acme` | Caddy automatic or Nginx + certbot |
| Mutual TLS | `files` | Caddy mTLS config |
| Tunnel terminates TLS | `off` behind tunnel | tunnel provider |

Ready configs: `deploy/caddy` and `deploy/nginx`.

## 5. VPN and tunnels

All of these are supported:

- WireGuard / ZeroTier / Tailscale between servers.
- SSH tunnels (`ssh -L 8080:10.20.30.40:8080 jump`).
- Cloudflare Tunnel, ngrok, Tailscale Funnel.
- Internal reverse proxy.

Keep WebSocket alive through the tunnel (HTTP/1.1 upgrade, long timeouts,
heartbeats). Behind NAT set `ws_dial = "always"` toward a reachable peer, or use
a relay when it lands.

## 6. Reverse proxy notes

- WebSocket: `proxy_http_version 1.1`, `Upgrade` and `Connection` headers,
  `proxy_read_timeout` of at least one hour.
- Do not buffer the WS stream (`proxy_buffering off` for Nginx upgrade location).
- Preserve `Host` or set it explicitly.
- Forwarding headers only from trusted proxies.
- Health checks on `/healthz`, readiness on `/readyz`.

## 7. Storage and backup

- SQLite file in `/data`, WAL enabled.
- `idmeshctl backup --out /backup/idmesh-YYYYMMDD.db` for online backups.
- Keep `/data/keys` (encrypted) in a separate backup with separate custody.
- Restore: stop the service, restore the DB and keys, start, verify `/readyz`.

## 8. Scaling

- One authority serves its namespace from one SQLite database; scale by
  running more authorities, not by replicating one authority's write path.
- Read-heavy deployments can place a proxy cache for static assets.
- Federation is peer-to-peer and stateless per connection, so many peers are
  bounded by file descriptors, not by a central bottleneck.
- For very large directories, revisit the storage adapter (interface is ready).

## 9. Observability

- JSON logs to stdout (`docker logs`), optional file sink.
- Prometheus metrics on `/metrics` (protect it or keep it on the internal network).
- Audit export to SIEM via webhook plugin.
- Alert on: failed logins spike, peer sync lag, outbox backlog, disk usage,
  certificate expiry.

## 10. Upgrades

1. Back up the database and keys.
2. Pull the new image, read the release notes and ADR changes.
3. Stop, run migrations (automatic on start, with a lock), start.
4. Check `/readyz` and federation sync status.
5. Roll back by restoring the backup if the migration is not reversible.

Migrations are numbered and forward-only; destructive steps require an
explicit flag.

## 11. Hardening checklist

- [ ] Non-root container user, read-only root filesystem where possible.
- [ ] TLS or a trusted VPN between nodes.
- [ ] Strong admin credentials and MFA.
- [ ] `allowed_redirect_uris` minimal per client.
- [ ] Rate limits enabled.
- [ ] Firewall: only the proxy ports reachable from the intended networks.
- [ ] Backups tested.
- [ ] Audit export configured.
- [ ] Peer tokens rotated on schedule.
