# Network-outage receipts + retry probe
Write-Output "== Recent Windows DNS/network events (last 2h) =="
$since = (Get-Date).AddHours(-2)
Get-WinEvent -FilterHashtable @{ LogName='System'; StartTime=$since } -ErrorAction SilentlyContinue |
  Where-Object { $_.ProviderName -match 'Dnscache|Dhcp|Netwtw|e1i|Tcpip|NlaSvc|WLAN' -and $_.LevelDisplayName -ne 'Information' } |
  Select-Object -First 10 TimeCreated, ProviderName, Id, LevelDisplayName,
    @{N='Msg';E={$_.Message.Substring(0,[Math]::Min(110,$_.Message.Length))}} |
  Format-List | Out-String

Write-Output "== Retry: Windows DNS =="
foreach ($h in @('api.kucoin.com','api.kraken.com','api.coingecko.com')) {
  $r = Resolve-DnsName $h -ErrorAction SilentlyContinue
  if ($r) { Write-Output ("OK   " + $h + " -> " + ($r | Where-Object {$_.IPAddress} | Select-Object -First 1 -ExpandProperty IPAddress)) }
  else { Write-Output ("FAIL " + $h) }
}
