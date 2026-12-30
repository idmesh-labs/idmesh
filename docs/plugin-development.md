# Plugin development

## 1. Two extension paths

| Path | Language | When to use |
| --- | --- | --- |
| In-process | V | You control the authority build and want minimal latency |
| Out-of-process | Any | Separate team, separate deployment, or untrusted code |

Both paths implement the same logical contracts: authentication methods,
notification senders, and (later) key wrapping or storage adapters.

## 2. In-process plugins (V)

```v
module myplugin

import idmesh

pub struct TotpMethod {}

pub fn (m TotpMethod) name() string {
	return 'totp'
}

pub fn (m TotpMethod) begin(ctx idmesh.AuthContext, req idmesh.AuthRequest) !idmesh.Challenge {
	return idmesh.Challenge{
		id: 'challenge-1'
		prompt: 'Enter the 6-digit code'
		data: {}
	}
}

pub fn (m TotpMethod) complete(ctx idmesh.AuthContext, req idmesh.AuthRequest, resp idmesh.AuthResponse) !idmesh.AuthResult {
	if resp.code == '123456' { // replace with a real verification
		return idmesh.AuthResult{ ok: true, amr: ['otp'] }
	}
	return error('invalid code')
}
```

Register built-ins in a central registry:

```v
fn register_auth_methods(mut host idmesh.PluginHost) {
	host.register_auth_method(TotpMethod{})
}
```

Config selects which registered plugins are active:

```toml
[auth]
first_factors = ["password", "magic_link"]
second_factors = ["totp", "email_otp"]
```

## 3. Core interfaces (shape)

```v
pub interface AuthMethod {
	name() string
	begin(ctx AuthContext, req AuthRequest) !Challenge
	complete(ctx AuthContext, req AuthRequest, resp AuthResponse) !AuthResult
}

pub interface Notifier {
	name() string
	send(msg Message) !
}

pub interface KeyWrapper {
	name() string
	wrap(plaintext []u8) ![]u8
	unwrap(ciphertext []u8) ![]u8
}
```

Types are defined in `idmesh-authority` and re-exported by the V SDK.

## 4. Out-of-process contract

A plugin is a small HTTP service. The authority calls it with signed requests.

```http
POST /v1/challenge
Authorization: HMAC-SHA256 <plugin-id> <signature>
Content-Type: application/json

{
  "challenge_id": "01J...",
  "user": { "fqid": "alice@s1.corp" },
  "method": "sms_otp",
  "context": { "ip": "10.0.0.5", "locale": "fa" }
}
```

```json
{ "challenge_id": "01J...", "prompt": "We sent you a code", "expires_in": 300 }
```

```http
POST /v1/verify
{ "challenge_id": "01J...", "code": "123456" }
```

```json
{ "ok": true, "amr": ["sms"], "attributes": { "phone_verified": "true" } }
```

```http
POST /v1/notify
{ "channel": "sms", "to": "+98...", "template": "otp", "data": { "code": "123456" } }
```

Rules:

- Requests are signed with a shared secret or the plugin's Ed25519 key; the
  plugin verifies the signature and a timestamp window.
- The plugin never receives password hashes or private keys.
- Timeouts are short (default 5 seconds), failures are isolated, and the
  authority continues with other methods or reports a clean error.
- The plugin is configured with a URL and a secret in `config.toml`; it is
  enabled explicitly by an administrator.

## 4b. User-data projection plugin (V and Go authorities)

Both `idmesh-labs/authority` (V) and `idmesh-labs/authority-go` (Go) let an
operator override the user details the authority receives and shares. Every
projection of user data passes through a `UserDataPlugin`:

| Surface | Applies to | Default fields |
| --- | --- | --- |
| `userinfo` | `GET /userinfo` | `sub`, `email`, `email_verified`, `avatar`, `additional` |
| `token` | extra claims in signed access tokens | `sub`, `email`, `email_verified`, `preferred_username`, `avatar`, `additional` |
| `admin` | `GET/POST/PATCH /admin/v1/users` | `uid`, `fqid`, `username`, `email`, `status`, `mfa_enabled`, `additional` |

`additional` is a user-editable JSON object with predefined `name` and `avatar`
keys (`name` replaced the old flat `display_name` field).

In-process, implement `UserDataPlugin` and assign it to `service.user_data_plugin`
(V: `project(ctx UserDataContext) !map[string]json2.Any`; Go:
`Project(ctx UserDataContext) (map[string]any, error)`).

Out-of-process, configure `user_data_plugin_url` and `user_data_plugin_secret`
(or `IDMESH_USER_DATA_PLUGIN_URL` / `IDMESH_USER_DATA_PLUGIN_SECRET`). The
authority POSTs:

```http
POST <url>
Content-Type: application/json
X-Plugin-Secret: <secret>

{ "surface": "userinfo", "user": {...}, "base": {...},
  "client_id": "shop", "node_id": "idm:s1.corp" }
```

and expects a JSON object of claims. Fields can be added, replaced or removed
per surface. Protocol invariants are enforced by the authority: token fields
`iss`, `sub`, `aud`, `exp`, `iat`, `jti`, `nonce`, `acr`, `amr`; `/userinfo`
`sub` from the verified token; admin `uid` and `fqid` from the stored record.
Failures log and fall back to the base claims. A single HTTP plugin works with
both the V and Go authorities because the wire contract is identical.

## 5. Configuration schema

Each plugin declares a JSON Schema (`plugin.json`) with its name, version,
kind, config fields and secrets. The authority validates the config on startup
and in the admin UI.

```json
{
  "name": "sms-gateway",
  "version": "0.1.0",
  "kind": "notifier",
  "config": { "endpoint": { "type": "string" }, "api_key": { "type": "string", "secret": true } }
}
```

## 6. Security requirements

- Least privilege: a notifier does not get user credentials.
- Secrets are passed only via config or environment, never logged.
- Rate limits and timeouts are enforced by the authority, not trusted to the
  plugin.
- Out-of-process plugins should run in their own container with a network policy
  allowing only the authority.
- Plugin output is untrusted input: validate and bound it.

## 7. Testing

- Unit tests in the plugin repo.
- A mock authority in the SDK/demo provides challenge/verify fixtures.
- The conformance suite checks the out-of-process contract.
- The demo network includes a sample out-of-process notifier.

## 8. Directory layout

In-process plugins live under `idmesh-authority/plugins/<name>/`. Out-of-process
plugins are separate repositories or folders deployed with their own Dockerfile
and registered in config.
