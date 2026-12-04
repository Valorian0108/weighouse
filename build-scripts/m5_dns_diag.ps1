# Diagnose: is DNS/network broken Windows-side or only inside WSL?
Write-Output "== Windows-side DNS =="
$r = Resolve-DnsName api.kucoin.com -ErrorAction SilentlyContinue
if ($r) { $r | Select-Object -First 2 Name, IPAddress | Format-Table -AutoSize | Out-String } else { Write-Output "DNS FAILED on Windows too" }

Write-Output "== Windows-side HTTPS to kraken =="
try {
  $resp = Invoke-WebRequest -Uri "https://api.kraken.com/0/public/Ticker?pair=GNOTUSD" -TimeoutSec 10 -UseBasicParsing
  Write-Output ("HTTP " + $resp.StatusCode + " : " + $resp.Content.Substring(0, [Math]::Min(150, $resp.Content.Length)))
} catch {
  Write-Output ("FAILED: " + $_.Exception.Message)
}

Write-Output "== WSL resolv.conf =="
wsl -e bash -c "cat /etc/resolv.conf 2>/dev/null | grep -v '^#'"

Write-Output "== WSL DNS via getent =="
wsl -e bash -c "getent hosts api.kucoin.com || echo 'WSL DNS FAIL'"
