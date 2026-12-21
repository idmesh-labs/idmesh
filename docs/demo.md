# Demo and testing

The demo is a real, small multi-authority mesh with fake users. It exists so
developers can exercise federation, links, revocation and offline behaviour
without touching production.

## 1. Topology

```
docker compose (idmesh-demo/docker-compose.yml)

  auth-corp    (authority)  ─┐
  auth-partner (authority)  ─┼─ shared signed trust bundle
  auth-lab     (authority, offline) ─┘
  shop         (system, Python SDK)
  portal       (system, Go SDK)
  console      (UI)
  mailpit      (email sink)
  sms-sink     (webhook sink)
```

All services are on one Docker network and addressed by service name and port,
which mirrors an internal IP-only network. A `--profile ip-only` variant uses
static IPs to test pure IP addressing.

## 2. Fake data

| User | Home | Methods | Notes |
| --- | --- | --- | --- |
| `admin@corp` | auth-corp | password + TOTP | can manage corp |
| `alice@corp` | auth-corp | password + email OTP | linked to `alice@partner` |
| `bob@corp` | auth-corp | passkey (dev) | MFA required |
| `alice@partner` | auth-partner | magic link | partner account |
| `carol@lab` | auth-lab | password | lab works offline |

Seeds live in `idmesh-demo/seed/users.json`; the script loads them through the
authority admin API once it exists (Phase 4).

## 3. Commands (target)

```sh
cd idmesh-demo
docker compose up --build
# or with profiles
docker compose --profile ip-only up --build
```

Console: http://localhost:8081
Authority endpoints: http://localhost:8082-8084

Reset:

```sh
docker compose down -v
```

## 4. Scenarios

1. **SSO.** Log in to `shop` through `auth-corp`; the shop gets a token and
   creates its own session.
2. **Account link.** Link `alice@corp` and `alice@partner`; verify it requires
   both signatures and that it does not transit to other accounts.
3. **Revocation.** Revoke a session family; verify peers receive the push and
   tokens are rejected.
4. **Offline authority.** Stop the network for `auth-lab`; local logins keep
   working, remote acceptance degrades according to `max_staleness`.
5. **Pull recovery.** Drop one WebSocket push; verify the periodic pull fills
   the gap.
6. **IP-only.** Run the `ip-only` profile; everything works without DNS names.
7. **Relay** (later). Push between two NATed nodes through the relay.

## 4b. API conformance

`scripts/api_conformance.ps1` in this repository is the endpoint-level
conformance harness for the authority. It builds `idmeshd`, starts it with a
throwaway data dir, and checks 28 behaviours with curl: discovery, OIDC and
JWKS, admin auth and user/client creation, the full login/consent/code/PKCE
token flow, userinfo, refresh rotation and reuse detection, revocation, peer
tokens, federation pull/keys/links, HTTP push (including idempotency and a
foreign-issuer rejection) and the WebSocket `hello` exchange. It exits non-zero
on the first failed check and prints PASS/FAIL per check.

```powershell
$env:VEXE = 'D:\MyProjects\v\v.exe'
powershell -ExecutionPolicy Bypass -File scripts/api_conformance.ps1
# API CONFORMANCE OK
```

## 5. Test levels

| Level | What | Tool |
| --- | --- | --- |
| Unit | Domain logic, crypto, storage | `v test` per V repo |
| Integration | HTTP endpoints, OAuth flows | V tests + fixtures |
| Conformance | SDKs against spec vectors | `idmesh-spec/conformance` |
| End-to-end | The demo mesh | Docker Compose + scripts |
| Chaos | Network cut, peer down, clock skew | Compose + scripts |

## 6. Demo configuration

- `--demo` flags enable seeded users, a fixed OTP printed to logs, and
  localhost-friendly TLS settings.
- Never run a demo-mode authority in production; it logs one-time codes.
- Fake keys and certificates are generated at startup and are not secrets.

## 7. Developing against the demo

- Point an SDK at `http://localhost:8082` with the `demo-shop` client.
- Use Mailpit at http://localhost:8025 to read magic links and OTP emails.
- `sms-sink` logs messages at http://localhost:8090.
- Inspect event logs with `idmeshctl events --peer idm:s2.demo`.
