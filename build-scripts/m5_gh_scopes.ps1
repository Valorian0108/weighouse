# Print the stored token's OAuth scopes (response header only; never the token).
$ErrorActionPreference = "Stop"
$credInput = "protocol=https`nhost=github.com`n"
$cred = $credInput | git credential fill
$token = ($cred | Select-String "^password=" ).ToString().Substring(9)
$r = Invoke-WebRequest -Uri "https://api.github.com/user" -Headers @{ Authorization = "token $token"; "User-Agent" = "diag" } -UseBasicParsing
Write-Output ("X-OAuth-Scopes: [" + $r.Headers["X-OAuth-Scopes"] + "]")
Write-Output ("X-Accepted-OAuth-Scopes: [" + $r.Headers["X-Accepted-OAuth-Scopes"] + "]")
SCOPES_DONE | Out-Null
Write-Output "SCOPES_DONE"
