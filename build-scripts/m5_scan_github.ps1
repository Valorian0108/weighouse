$ErrorActionPreference = 'Stop'
$out = "protocol=https`nhost=github.com`n" | git credential fill 2>$null
$tok = (($out | Select-String '^password=').ToString()).Substring(9)
$h = @{ Authorization = "token $tok"; 'User-Agent' = 'gfeed-rescan'; Accept = 'application/vnd.github+json' }

function Show-Repos($q) {
  Write-Host "=== repo search: $q ==="
  try {
    $url = 'https://api.github.com/search/repositories?q=' + [uri]::EscapeDataString($q) + '&sort=updated&per_page=10'
    $r = Invoke-RestMethod -Uri $url -Headers $h
    Write-Host ("total: " + $r.total_count)
    foreach ($it in $r.items) {
      $d = $it.description
      if ($d -and $d.Length -gt 110) { $d = $d.Substring(0,110) }
      Write-Host ($it.full_name + ' | pushed ' + $it.pushed_at + ' | ' + $d)
    }
  } catch { Write-Host ("ERR: " + $_.Exception.Message) }
  Write-Host ''
}

Show-Repos 'gnot oracle'
Show-Repos 'gno.land oracle'
Show-Repos 'gnoland price feed'
Show-Repos 'gnot price'
Show-Repos 'gno oracle price'

function Show-Code($q) {
  Write-Host "=== code search: $q ==="
  try {
    $url = 'https://api.github.com/search/code?q=' + [uri]::EscapeDataString($q) + '&per_page=10'
    $r = Invoke-RestMethod -Uri $url -Headers $h
    Write-Host ("total: " + $r.total_count)
    foreach ($it in $r.items) {
      Write-Host ($it.repository.full_name + ' :: ' + $it.path)
    }
  } catch { Write-Host ("ERR: " + $_.Exception.Message) }
  Write-Host ''
}

Show-Code 'GNOT-USD oracle'
Show-Code 'SubmitPrice GNOT'
Write-Host 'SCAN_DONE'
