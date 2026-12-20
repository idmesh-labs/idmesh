# Transport: HTTP, WebSocket, tunnels

## 1. Two transports, one contract

| Transport | Used for | Default |
| --- | --- | --- |
| HTTP/1.1 + TLS (optional) | OAuth endpoints, discovery, JWKS, admin API, event pull | always available |
| WebSocket (`ws` / `wss`) | Push notifications and live event envelopes | default for push |
| Relay inbox (HTTP) | Push when neither side can accept inbound connections | later phase |

Both carry the same signed JSON envelopes, so a missing WebSocket only changes
latency, not correctness.

## 2. Addressing: IP, port, hostname, tunnel

A node's identity is independent of its address. The following are all valid
endpoint values in peer config and trust bundles:

```toml
url = "http://10.20.30.40:8080"       # private IP and port
url = "https://s2.corp.local"          # internal DNS
url = "https://s2.tailnet.example"     # VPN / mesh name
url = "https://id-s2.example.com"      # public
url = "wss://10.20.30.41:8443"         # WebSocket endpoint directly
```

When TLS is used with an IP address, the certificate must contain an IP SAN
(`idmeshctl cert issue --san ip:10.20.30.40 --san dns:s2.corp.local`).

Forwarding headers (`X-Forwarded-For`, `X-Forwarded-Proto`, `X-Real-IP`) are
honoured only when the immediate peer is listed in `trusted_proxies`.

## 3. WebSocket stream

```http
GET /federation/v1/stream HTTP/1.1
Host: s2.corp:8080
Upgrade: websocket
Connection: Upgrade
Sec-WebSocket-Key: ...
Sec-WebSocket-Version: 13
Authorization: Bearer idmp_<peer>_<secret>
X-IdMesh-Node: idm:s1.corp
```

- One stream per peer pair. If `ws_dial = auto`, the side that can make
  outbound connections dials (important behind NAT).
- Server-to-server messages are individually signed envelopes (JWS).
- The receiver acknowledges each `seq`; unacknowledged events are retried from
  the outbox.
- A gap in `seq` (or a hash mismatch) triggers a pull for the missing range.
- Heartbeat ping/pong every 30 seconds; idle timeout 90 seconds; exponential
  reconnect with jitter.

### Envelope

```json
{
  "v": 1,
  "kind": "event",
  "from": "idm:s1.corp",
  "to": "idm:s2.corp",
  "event": { "seq": 42, "type": "account.link", "issuer": "idm:s1.corp", "payload": {}, "sig": "..." },
  "sent_at": "2026-12-20T10:00:01Z",
  "msg_id": "01J...",
  "sig": "base64url(JWS over the canonical envelope)"
}
```

### Configuration

```toml
[sync]
default_mode = "both"
push_transport = "ws"      # ws | http | relay | none
pull_interval = "60s"

[peers.s2]
url = "http://10.20.30.41:8080"
sync_mode = "both"
push_transport = "ws"
ws_dial = "auto"          # auto | always | never
```

## 4. HTTP push and pull

```http
POST /federation/v1/events        # signed envelope, at-least-once
GET  /federation/v1/events?since=41&limit=100
```

Pull returns `{ "events": [...], "next": 51, "has_more": true }`. Both endpoints
require a peer token with the matching scope.

## 5. Peer tokens

```http
Authorization: Bearer idmp_<peer_id>_<secret>
```

- 256-bit random secret, prefixed for identification, stored hashed, scoped,
  expiring, revocable and rotatable.
- The token authorizes the connection; the node signature authorizes content.
- Optional mTLS can be layered on top for high-value authorities.

## 6. TLS modes

```toml
[tls]
mode = "off"        # off | internal | acme | files
cert = ""
key = ""
ca = ""
```

| Mode | Use |
| --- | --- |
| `off` | Trusted network, VPN, tunnel, or demo on localhost |
| `internal` | Organization CA; supports IP SANs |
| `acme` | Public domain behind Caddy or Nginx with ACME |
| `files` | Arbitrary certificate/key files |

Even with `mode = "off"` every federation message is signed, and optionally
encrypted (JWE).

## 7. Reverse proxies

Ready-made configs live in `deploy/caddy` and `deploy/nginx`:

| Scenario | Caddy | Nginx |
| --- | --- | --- |
| Internal, plain HTTP | `Caddyfile.ip-http` | `ip-http.conf` |
| Internal CA TLS | `Caddyfile.internal-tls` | `internal-tls.conf` |
| Public domain + ACME | `Caddyfile.public` | `public.conf` |
| Mutual TLS | `Caddyfile.mtls` | - |

WebSocket needs `Upgrade`/`Connection` headers and long read timeouts; the
provided configs already set them.

## 8. VPNs and tunnels

Supported and documented topologies:

- WireGuard, ZeroTier or Tailscale between servers,
- SSH tunnels (`ssh -L` / `-R`),
- Cloudflare Tunnel, ngrok or Tailscale Funnel,
- an internal reverse proxy.

Design rules:

- `listen` and `advertise_url` are separate: behind a tunnel the outside address
  differs from the local one.
- Identity comes from the peer token and the node signature, not from the source
  IP.
- Only trusted proxies may set forwarding headers.
- Keep WebSocket alive through tunnels: HTTP/1.1 upgrade, long timeouts, and
  heartbeats.
- A node behind NAT sets `ws_dial = "always"` toward a reachable peer, or uses a
  relay.

## 9. Rate limits and resilience

Per IP, per user, per client, per peer and per endpoint. Stricter for login,
OTP, magic links, invitations and federation. Temporary lockout with backoff and
an audit record, never a permanent lock.

```toml
[security.rate_limit]
login = "5/min"
otp_verify = "3/5m"
magic_link = "5/15m"
federation = "120/min"
ws_messages = "300/min"

[security]
request_timeout = "15s"
ws_idle_timeout = "90s"
outbox_max_attempts = 20
```
