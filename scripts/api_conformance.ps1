# Endpoint-level API conformance for the idmesh authority.
#
# Builds idmeshd and the WebSocket probe, starts the authority on local ports
# with a throwaway data dir, exercises the documented API end to end, and
# prints PASS/FAIL per check.
#
# Usage:
#   $env:VEXE = 'D:\MyProjects\v\v.exe'      # or have `v` on PATH
#   powershell -ExecutionPolicy Bypass -File scripts/api_conformance.ps1
#
# Requires: V, curl.exe (Windows 10+), an open local port 18080/18082.

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$vExe = if ($env:VEXE) { $env:VEXE } else { 'v' }
$tmp = Join-Path $env:TEMP ("idmesh-conformance-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force $tmp | Out-Null

$script:failures = 0
function Check([string]$Name, [bool]$Condition) {
    if ($Condition) {
        Write-Output "PASS  $Name"
    } else {
        Write-Output "FAIL  $Name"
        $script:failures++
    }
}

function Join-Output($Value) { return ($Value -join "`n") }

$base = 'http://127.0.0.1:18080'
$wsBase = 'ws://127.0.0.1:18082'

$env:VJOBS = '1'
& $vExe -o "$tmp/idmeshd.exe" "$root/idmesh-authority/cmd/idmeshd"
if ($LASTEXITCODE -ne 0) { throw 'authority build failed' }

$env:IDMESH_NODE_ID = 'idm:s1.corp'
$env:IDMESH_LISTEN = '127.0.0.1:18080'
$env:IDMESH_WS_LISTEN = '127.0.0.1:18082'
$env:IDMESH_ADMIN_TOKEN = 'conformance-admin'
$env:IDMESH_DATA_DIR = $tmp

$daemon = Start-Process -FilePath "$tmp/idmeshd.exe" `
    -ArgumentList '--config', "$tmp/missing.toml" `
    -NoNewWindow -RedirectStandardOutput "$tmp/out.log" `
    -RedirectStandardError "$tmp/err.log" -PassThru
Start-Sleep -Seconds 3
try {
    # --- discovery ---
    $health = Join-Output (curl.exe -s "$base/healthz")
    Check 'GET /healthz' ($health -eq 'ok')

    $metadata = Join-Output (curl.exe -s "$base/.well-known/identity-node.json")
    Check 'discovery node_id' ($metadata -match '"node_id":"idm:s1.corp"')
    Check 'discovery endpoints' (($metadata -match '/oauth/token') -and ($metadata -match '/federation/v1/events'))
    Check 'discovery encryption key' ($metadata -match '"crv":"X25519"')

    $oidc = Join-Output (curl.exe -s "$base/.well-known/openid-configuration")
    Check 'OIDC configuration' (($oidc -match '"issuer":"idm:s1.corp"') -and ($oidc -match 'S256'))

    $jwks = Join-Output (curl.exe -s "$base/oauth/jwks.json")
    Check 'JWKS' (($jwks -match '"kty":"OKP"') -and ($jwks -match '"crv":"Ed25519"'))

    # --- admin ---
    $adminUnauth = curl.exe -s -o NUL -w '%{http_code}' "$base/admin/v1/users"
    Check 'admin requires token' ($adminUnauth -eq '401')

    $user = Join-Output (curl.exe -s -X POST -H 'X-Admin-Token: conformance-admin' -H 'Content-Type: application/json' -d '{\"username\":\"alice\",\"password\":\"secret12345\",\"display_name\":\"Alice\",\"email\":\"alice@corp.local\"}' "$base/admin/v1/users")
    Check 'admin creates user' ($user -match 'alice@idm:s1.corp')

    $client = Join-Output (curl.exe -s -X POST -H 'X-Admin-Token: conformance-admin' -H 'Content-Type: application/json' -d '{\"client_id\":\"shop\",\"name\":\"Shop\",\"redirect_uris\":[\"http://shop.local/cb\"]}' "$base/admin/v1/clients")
    Check 'admin creates client' ($client -match '"client_secret":"')

    # --- OAuth code + PKCE flow ---
    $verifier = 'conformance-verifier-0123456789'
    $sha = [System.Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::ASCII.GetBytes($verifier))
    $challenge = [Convert]::ToBase64String($sha).TrimEnd('=').Replace('+', '-').Replace('/', '_')
    $redirect = 'http%3A%2F%2Fshop.local%2Fcb'
    $authorizeUrl = "$base/oauth/authorize?client_id=shop&redirect_uri=$redirect&response_type=code&state=st-1&nonce=n-1&code_challenge=$challenge&code_challenge_method=S256"

    $authorizePage = Join-Output (curl.exe -s -c "$tmp/cookies.txt" $authorizeUrl)
    $requestId = [regex]::Match($authorizePage, 'name="request_id" value="([^"]+)"').Groups[1].Value
    Check 'authorize renders login form' (($requestId -ne '') -and ($authorizePage -match 'magic'))

    $login = Join-Output (curl.exe -s -D - -o NUL -b "$tmp/cookies.txt" -c "$tmp/cookies.txt" -X POST -d "request_id=$requestId&username=alice&password=secret12345" "$base/oauth/login")
    Check 'login redirects to consent' (($login -match '303') -and ($login -match '/oauth/consent'))

    $consent = Join-Output (curl.exe -s -b "$tmp/cookies.txt" "$base/oauth/consent?request_id=$requestId")
    Check 'consent page' (($consent -match 'Approve') -and ($consent -match 'openid'))

    $approve = Join-Output (curl.exe -s -D - -o NUL -b "$tmp/cookies.txt" -X POST -d "request_id=$requestId&decision=approve" "$base/oauth/consent")
    $location = [regex]::Match($approve, '(?im)^location: (.+)$').Groups[1].Value.Trim()
    $code = [regex]::Match($location, 'code=([^&]+)').Groups[1].Value
    Check 'consent issues a code' (($code -ne '') -and ($location -match 'state=st-1'))

    $tokens = Join-Output (curl.exe -s -X POST -d "grant_type=authorization_code&code=$code&redirect_uri=$redirect&client_id=shop&code_verifier=$verifier" "$base/oauth/token")
    $access = [regex]::Match($tokens, '"access_token":"([^"]+)"').Groups[1].Value
    $refresh = [regex]::Match($tokens, '"refresh_token":"([^"]+)"').Groups[1].Value
    Check 'token exchange' (($access -ne '') -and ($refresh -ne ''))

    $info = Join-Output (curl.exe -s -H "Authorization: Bearer $access" "$base/userinfo")
    Check 'userinfo' ($info -match '"sub":"alice@idm:s1.corp"')

    $refreshed = Join-Output (curl.exe -s -X POST -d "grant_type=refresh_token&refresh_token=$refresh&client_id=shop" "$base/oauth/token")
    Check 'refresh rotation' (($refreshed -match '"refresh_token":"') -and ($refreshed -ne $tokens))

    $reuseStatus = curl.exe -s -o NUL -w '%{http_code}' -X POST -d "grant_type=refresh_token&refresh_token=$refresh&client_id=shop" "$base/oauth/token"
    Check 'refresh reuse rejected' ($reuseStatus -eq '400')

    $revokeStatus = curl.exe -s -o NUL -w '%{http_code}' -X POST -d "token=$refresh&client_id=shop" "$base/oauth/revoke"
    Check 'revoke' ($revokeStatus -eq '200')

    # --- federation ---
    $peerAdd = Join-Output (curl.exe -s -X POST -H 'X-Admin-Token: conformance-admin' -H 'Content-Type: application/json' -d '{\"node_id\":\"idm:s2.corp\",\"url\":\"http://127.0.0.1:18083\"}' "$base/admin/v1/peers")
    Check 'admin adds peer' ($peerAdd -match '"status":"ok"')

    $peerTokenJson = Join-Output (curl.exe -s -X POST -H 'X-Admin-Token: conformance-admin' "$base/admin/v1/peers/idm:s2.corp/token")
    $peerToken = [regex]::Match($peerTokenJson, '"peer_token":"([^"]+)"').Groups[1].Value
    Check 'issue peer token' ($peerToken -ne '')

    $federationStatus = curl.exe -s -o NUL -w '%{http_code}' "$base/federation/v1/events"
    Check 'federation requires peer token' ($federationStatus -eq '401')

    $events = Join-Output (curl.exe -s -H "Authorization: Bearer $peerToken" "$base/federation/v1/events?since=0&limit=10")
    Check 'federation pull' ($events -match '"events":\[')

    $keys = Join-Output (curl.exe -s -H "Authorization: Bearer $peerToken" "$base/federation/v1/keys")
    Check 'federation keys' ($keys -match '"node_id":"idm:s1.corp"')

    $links = Join-Output (curl.exe -s -H "Authorization: Bearer $peerToken" "$base/federation/v1/links?fqid=alice@idm:s1.corp")
    Check 'federation links' ($links -match '^\[')

    $event = '{\"seq\":1,\"prev\":\"\",\"type\":\"account.link\",\"issuer\":\"idm:s2.corp\",\"iat\":\"2026-01-01T00:00:00Z\",\"payload\":{\"a\":\"alice@s2.corp\"},\"sig\":\"sig\"}'
    $push = Join-Output (curl.exe -s -X POST -H "Authorization: Bearer $peerToken" -H 'Content-Type: application/json' -d $event "$base/federation/v1/events")
    Check 'HTTP push' ($push -match '"seq":1')
    $pushAgain = Join-Output (curl.exe -s -X POST -H "Authorization: Bearer $peerToken" -H 'Content-Type: application/json' -d $event "$base/federation/v1/events")
    Check 'HTTP push idempotent' ($pushAgain -match '"seq":1')
    $foreign = '{\"seq\":2,\"prev\":\"\",\"type\":\"account.link\",\"issuer\":\"idm:s9.corp\",\"iat\":\"2026-01-01T00:00:00Z\",\"payload\":{},\"sig\":\"sig\"}'
    $foreignStatus = curl.exe -s -o NUL -w '%{http_code}' -X POST -H "Authorization: Bearer $peerToken" -H 'Content-Type: application/json' -d $foreign "$base/federation/v1/events"
    Check 'HTTP push rejects foreign issuer' ($foreignStatus -eq '400')

    # --- WebSocket stream ---
    & $vExe -o "$tmp/ws_probe.exe" "$root/scripts/ws_probe.v"
    if ($LASTEXITCODE -ne 0) { throw 'ws probe build failed' }
    $wsReply = Join-Output (& "$tmp/ws_probe.exe" "$wsBase/federation/v1/stream" $peerToken)
    Check 'WebSocket hello' (($wsReply -match '"kind":"hello"') -and ($wsReply -match 'idm:s1.corp'))
} finally {
    Stop-Process -Id $daemon.Id -Force -ErrorAction SilentlyContinue
}

if ($script:failures -gt 0) {
    Write-Output "API CONFORMANCE FAILED: $($script:failures) check(s)"
    exit 1
}
Write-Output 'API CONFORMANCE OK'
