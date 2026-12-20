# SDK integration

The SDKs wrap the HTTP API and the token verification rules. They never
implement the authority itself.

## 1. Common surface

| Capability | Description |
| --- | --- |
| `Config` | authority URL, client id/secret, redirect URI, scopes, timeout |
| `Client` | discovery, authorize URL, code exchange, refresh, revoke |
| `verify_token` | JWKS cache, signature, `iss`/`aud`/`exp`/`nonce` checks |
| `Middleware` | framework integration for the login callback and session |
| `Federation` | event pull, push handler, account link helpers |
| `Testing` | mock authority, fixture tokens, demo seed |

## 2. Integration rule

Each host system keeps its own users and sessions. The SDK:

1. redirects the user to their home authority,
2. verifies the returned code and token,
3. maps the FQID to a local account (create, link or reject per policy),
4. creates a local session.

It does not replace the host's authorization logic.

## 3. Language examples

### V (veb)

```v
import idmesh
import veb

pub struct Context {
	veb.Context
}

pub struct App {
	idmesh_id idmesh.Client
}

@['/login'; get]
pub fn (app &App) login(mut ctx Context) veb.Result {
	return ctx.redirect(app.idmesh_id.authorize_url('http://localhost:8080/callback'))
}
```

### JavaScript / TypeScript (Express)

```ts
import { Client } from '@idmesh/sdk'

const idmesh = new Client({
  authorityUrl: 'http://10.20.30.40:8080',
  clientId: 'portal',
  clientSecret: process.env.IDMESH_CLIENT_SECRET,
  redirectUri: 'http://localhost:3000/callback',
})

app.get('/login', (req, res) => res.redirect(idmesh.authorizeUrl()))
app.get('/callback', async (req, res) => {
  const tokens = await idmesh.exchangeCode(req.query.code as string)
  const claims = await idmesh.verifyToken(tokens.access_token)
  req.session.user = claims.sub
  res.redirect('/')
})
```

### Go (net/http)

```go
client := idmesh.NewClient(idmesh.Config{
	AuthorityURL: "http://10.20.30.40:8080",
	ClientID:     "portal",
	RedirectURI:  "http://localhost:8080/callback",
})

http.Handle("/login", client.LoginHandler())
http.Handle("/callback", client.CallbackHandler(func(w http.ResponseWriter, r *http.Request, claims idmesh.Claims) {
	http.SetCookie(w, &http.Cookie{Name: "uid", Value: claims.Subject, HttpOnly: true})
	http.Redirect(w, r, "/", http.StatusFound)
}))
```

### Python (FastAPI)

```python
from fastapi import FastAPI
from idmesh import Client

idmesh = Client(
    authority_url="http://10.20.30.40:8080",
    client_id="portal",
    redirect_uri="http://localhost:8000/callback",
)

app = FastAPI()

@app.get("/login")
def login():
    return RedirectResponse(idmesh.authorize_url())

@app.get("/callback")
async def callback(code: str):
    tokens = await idmesh.exchange_code(code)
    claims = await idmesh.verify_token(tokens.access_token)
    return {"user": claims.sub}
```

The snippets above are illustrative; the SDK code in the repos is the source of
truth.

## 4. Framework support matrix

| Language | Framework | Status |
| --- | --- | --- |
| V | veb | Phase 5 |
| JS/TS | Express, Fastify, Hono | Phase 7 |
| Go | net/http | Phase 7 |
| Python | FastAPI, Django, Flask | Phase 7 |

## 5. Token verification rules

Every SDK implements the checklist in [security.md](security.md#4-token-validation-checklist-rps-and-sdk-middleware).
The conformance suite in `idmesh-spec/conformance` provides valid, expired,
wrong-audience, wrong-issuer, bad-signature and replayed tokens.

## 6. Offline behaviour in host systems

- A host system that trusts a remote authority must configure `max_staleness`.
- With an unreachable authority: continue with cached keys and revocation data
  until the limit, then fail closed for sensitive actions.
- Local users of the host authority are unaffected.

## 7. Installing the V SDK

The V SDK module is `idmesh` (folder `idmesh/` inside `idmesh-sdk-v`). Options:

```sh
# Development: run from the SDK repo root, import resolves locally
v run examples/basic/main.v

# System-wide: place the module where V looks for `import idmesh`
git clone <sdk-repo> ~/.vmodules/idmesh
# or, on Windows: git clone <sdk-repo> %USERPROFILE%\.vmodules\idmesh
```

Host projects can also vendor the `idmesh/` folder directly.

## 8. Testing your integration

- Use `idmesh-demo` authorities with fake users.
- Use the SDK mock authority for unit tests.
- Run the conformance vectors in CI.
