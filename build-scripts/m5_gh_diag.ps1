# Diagnose stored GitHub credential: does it authenticate at all? Print STATUS CODES + login only, never the token.
$ErrorActionPreference = "Stop"
$credInput = "protocol=https`nhost=github.com`n"
$cred = $credInput | git credential fill
$token = ($cred | Select-String "^password=" ).ToString().Substring(9)
$username = ($cred | Select-String "^username=" ).ToString().Substring(9)
Write-Output ("credential username: " + $username + " | token length: " + $token.Length + " | prefix: " + $token.Substring(0, [Math]::Min(4, $token.Length)) + "...")
function TryGet($url) {
  try {
    $r = Invoke-WebRequest -Uri $url -Headers @{ Authorization = "token $token"; "User-Agent" = "diag" } -UseBasicParsing
    Write-Output ("GET $url -> " + [int]$r.StatusCode)
    return $r
  } catch {
    Write-Output ("GET $url -> " + [int]$_.Exception.Response.StatusCode)
    return $null
  }
}
$r1 = TryGet "https://api.github.com/user"
if ($r1) { Write-Output ("login: " + ($r1.Content | ConvertFrom-Json).login) }
TryGet "https://api.github.com/repos/Valorian0108/paceholder" | Out-Null
DIAG_DONE
