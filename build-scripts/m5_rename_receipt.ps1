# Receipt: confirm the owner's manual rename on GitHub (status + names only, never the token).
$ErrorActionPreference = "Stop"
$credInput = "protocol=https`nhost=github.com`n"
$cred = $credInput | git credential fill
$token = ($cred | Select-String "^password=" ).ToString().Substring(9)
$h = @{ Authorization = "token $token"; "User-Agent" = "diag"; Accept = "application/vnd.github+json" }
try {
  $r = Invoke-RestMethod -Uri "https://api.github.com/repos/Valorian0108/the_waag" -Headers $h
  Write-Output ("the_waag: full_name=" + $r.full_name + " private=" + $r.private + " default_branch=" + $r.default_branch)
} catch { Write-Output ("the_waag: HTTP " + [int]$_.Exception.Response.StatusCode) }
try {
  $r2 = Invoke-WebRequest -Uri "https://api.github.com/repos/Valorian0108/paceholder" -Headers $h -UseBasicParsing -MaximumRedirection 0
  Write-Output ("paceholder: HTTP " + [int]$r2.StatusCode)
} catch {
  $sc = [int]$_.Exception.Response.StatusCode
  $loc = $_.Exception.Response.Headers["Location"]
  Write-Output ("paceholder: HTTP $sc -> Location: $loc")
}
Write-Output "RENAME_RECEIPT_DONE"
