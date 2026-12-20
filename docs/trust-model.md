# Trust model

## 1. Goals

- No single authority is required for the mesh to work.
- A compromised authority cannot impersonate users of another authority.
- Trust is an explicit, auditable administrative decision.
- The mesh works on private networks and air-gapped environments.

## 2. What trust means

A node trusts a peer when its administrator has added that peer (with its
signing keys) to the trust configuration. Trust is pairwise and directional:

- A trusts B does not imply B trusts A.
- A trusts B and B trusts C does not imply A trusts C. Transitive trust is off
  by default; if an admin enables it, a hop limit and an explicit policy entry
  are required.

Trust levels:

| Level | Meaning |
| --- | --- |
| `limited` | Verify signatures, accept only revocations and keys |
| `full` | Accept events, links and login assertions from this peer |

## 3. Trust anchors

There is no runtime central server, but there is a bootstrap anchor:
a signed **trust bundle**.

```json
{
  "version": 3,
  "issued_at": "2026-12-20T00:00:00Z",
  "expires_at": "2027-12-20T00:00:00Z",
  "nodes": [
    {
      "node_id": "idm:s1.corp",
      "endpoints": ["http://10.20.30.40:8080", "https://s1.tailnet.example"],
      "keys": [{ "kid": "s1-2026-01", "alg": "EdDSA", "jwk": {} }],
      "encryption_keys": [{ "kid": "s1-enc-01", "alg": "X25519", "jwk": {} }]
    }
  ],
  "revocations": { "since": "2026-12-01T00:00:00Z", "entries": [] },
  "signatures": [{ "node_id": "idm:s1.corp", "sig": "..." }]
}
```

- Distributed out of band: configuration management, a shared drive, or fetched
  from any already-trusted peer.
- The initial anchor is verified by comparing fingerprints out of band
  (like an administrator-managed `known_hosts`).
- Once running, bundles are refreshed from trusted peers (pull), and changes
  are pushed.

## 4. Peer onboarding

1. Admin A runs `idmeshctl peer invite` and gets a short-lived, single-use token
   and A's endpoint.
2. Admin B runs `idmeshctl peer join --url ... --token ...`.
3. A approves B after verifying B's node id and key fingerprint out of band.
4. Both sides store the peer's signing key and issue scoped peer credentials.
5. Optionally, A and B exchange trust bundles to inherit other known peers
   (each addition still requires explicit approval unless policy says otherwise).

## 5. Keys

- Signing: Ed25519, one active key per node, rotated with overlap.
- Encryption: X25519 for JWE key agreement.
- Rotation is an event in the node log (`key.rotate`) signed by the old key.
- Private keys are encrypted at rest; the wrapping key is stored separately
  (file, environment, or KMS-backed via a plugin).
- Compromise response: publish a revocation for the old key, rotate, and push to
  all peers. A revoked key is rejected even if a bundle still lists it.

## 6. Revocation

- Short-lived tokens expire.
- Signed revocation bundles are pulled regularly and included in trust bundles.
- Urgent revocations are pushed over WebSocket.
- Staleness policy is explicit per node (`max_staleness`); sensitive operations
  fail closed when a peer is too stale.

## 7. What a compromised peer can and cannot do

| Can | Cannot |
| --- | --- |
| Issue anything for its own namespace | Issue claims for another authority's namespace |
| Read events it is trusted to receive | Read events of peers it is not trusted by |
| Send malicious but signed events from itself | Forge signatures from other nodes |
| Deny service for itself | Rewrite other nodes' logs (hash chain + signatures) |

If B is compromised, A must revoke B's keys and stop trusting B. The blast
radius is limited to what B was trusted to see and what B's namespace can assert.

## 8. Privacy

- Directory data is not replicated between peers.
- Pairwise subject identifiers are an option: each RP sees a different `sub`
  for the same user. Account links intentionally create correlation, so link
  sharing is a policy decision.
- Event visibility is scoped per event type.

## 9. Out of scope

- Preventing a malicious administrator of an authority from misusing it.
- Protecting endpoints already compromised by malware.
- Global user uniqueness or a single global identity.
