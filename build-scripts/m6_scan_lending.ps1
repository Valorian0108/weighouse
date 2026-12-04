$ErrorActionPreference = 'Stop'
$outFile = 'C:\Users\USER\computing  logic\m6_scan_lending_out.txt'
$out = "protocol=https`nhost=github.com`n" | git credential fill 2>$null
$tok = (($out | Select-String '^password=').ToString()).Substring(9)
$h = @{ Authorization = "token $tok"; 'User-Agent' = 'gfeed-m6-scan'; Accept = 'application/vnd.github+json' }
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

Add-Repos 'gnoland lending'
Add-Repos 'gno money market'
Add-Repos 'gno lending realm'
Add-Repos 'gno.land lending'
Add-Code 'GetPrice lending gno.land'
Add-Code 'liquidation gno.land/r realm'
Add-Code 'healthFactor gno realm'
Add-Code 'borrow collateral gno.land'

# tx-exports: full recursive tree, filter for lending-ish package names on both chains
$script:lines += "=== tx-exports tree filter (onyx + mainnet extracted pkgs) ==="
try {
  $tree = Invoke-RestMethod -Uri 'https://api.github.com/repos/gnolang/tx-exports/git/trees/master?recursive=1' -Headers $h
  $script:lines += ("tree truncated: " + $tree.truncated + " | entries: " + $tree.tree.Count)
  $pat = 'lend|borrow|liquidat|money|market|cdp|stable|collateral|loan|credit|vault'
  $hits = $tree.tree | Where-Object { $_.path -match 'extracted' -and $_.path -match $pat } | Select-Object -ExpandProperty path -Unique
  if ($hits) { $script:lines += $hits } else { $script:lines += 'NO MATCHES' }
} catch { $script:lines += ("ERR: " + $_.Exception.Message) }
$script:lines += ''
$script:lines += 'SCAN_DONE'
Set-Content -Path $outFile -Value $script:lines -Encoding UTF8
Write-Host "written to $outFile"
