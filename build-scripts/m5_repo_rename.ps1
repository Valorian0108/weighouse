# M5: rename GitHub repo paceholder -> waag (ledger O20 pre-approved mechanism: rename, old URL redirects).
# Token from stored git credential; NEVER printed.
$ErrorActionPreference = "Stop"
$credInput = "protocol=https`nhost=github.com`n"
$cred = $credInput | git credential fill
$token = ($cred | Select-String "^password=" ).ToString().Substring(9)
if (-not $token) { Write-Output "RENAME_FAILED: no token from credential helper"; exit 1 }
$headers = @{ Authorization = "token $token"; Accept = "application/vnd.github+json"; "User-Agent" = "gfeed-rename" }
$body = @{ name = "waag" } | ConvertTo-Json
try {
  $r = Invoke-RestMethod -Method Patch -Uri "https://api.github.com/repos/Valorian0108/paceholder" -Headers $headers -Body $body -ContentType "application/json"
  Write-Output ("RENAME_OK new_full_name=" + $r.full_name + " html=" + $r.html_url)
} catch {
  Write-Output ("RENAME_FAILED: " + $_.Exception.Message)
  if ($_.ErrorDetails) { Write-Output $_.ErrorDetails.Message }
  exit 1
}
