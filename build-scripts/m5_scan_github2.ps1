$ErrorActionPreference = 'Stop'
$outFile = 'C:\Users\USER\computing  logic\m5_scan_github2_out.txt'
$out = "protocol=https`nhost=github.com`n" | git credential fill 2>$null
$tok = (($out | Select-String '^password=').ToString()).Substring(9)
$h = @{ Authorization = "token $tok"; 'User-Agent' = 'gfeed-rescan'; Accept = 'application/vnd.github+json' }
$script:lines = @()

function Add-Code($q) {
  $script:lines += "=== code search: $q ==="
  try {
    $url = 'https://api.github.com/search/code?q=' + [uri]::EscapeDataString($q) + '&per_page=30'
    $r = Invoke-RestMethod -Uri $url -Headers $h
    $script:lines += ("total: " + $r.total_count)
    foreach ($it in $r.items) {
      $script:lines += ($it.repository.full_name + ' :: ' + $it.path)
    }
  } catch { $script:lines += ("ERR: " + $_.Exception.Message) }
  $script:lines += ''
}

function Add-Repos($q) {
  $script:lines += "=== repo search: $q ==="
  try {
    $url = 'https://api.github.com/search/repositories?q=' + [uri]::EscapeDataString($q) + '&sort=updated&per_page=15'
    $r = Invoke-RestMethod -Uri $url -Headers $h
    $script:lines += ("total: " + $r.total_count)
    foreach ($it in $r.items) {
      $d = $it.description
      if ($d -and $d.Length -gt 120) { $d = $d.Substring(0,120) }
      $script:lines += ($it.full_name + ' | pushed ' + $it.pushed_at + ' | ' + $d)
    }
  } catch { $script:lines += ("ERR: " + $_.Exception.Message) }
  $script:lines += ''
}

Add-Repos 'gnoland oracle'
Add-Repos 'gno realm oracle'
Add-Repos 'gnot usd'
Add-Code 'GNOT-USD oracle'
Add-Code 'SubmitPrice GNOT'
Add-Code 'gnot price feed realm'
$script:lines += 'SCAN_DONE'
Set-Content -Path $outFile -Value $script:lines -Encoding UTF8
Write-Host "written to $outFile"
