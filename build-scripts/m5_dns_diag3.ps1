ipconfig /flushdns | Out-Null
Write-Output "== against local resolver =="
foreach ($h in @('api.kucoin.com','api.kraken.com')) {
  $r = Resolve-DnsName $h -ErrorAction SilentlyContinue
  if ($r) { Write-Output ("OK   " + $h) } else { Write-Output ("FAIL " + $h) }
}
Write-Output "== against 1.1.1.1 explicitly =="
foreach ($h in @('api.kucoin.com','api.kraken.com')) {
  $r = Resolve-DnsName $h -Server 1.1.1.1 -ErrorAction SilentlyContinue
  if ($r) { Write-Output ("OK   " + $h + " -> " + ($r | Where-Object {$_.IPAddress} | Select-Object -First 1 -ExpandProperty IPAddress)) }
  else { Write-Output ("FAIL " + $h + " (even via 1.1.1.1)") }
}
Write-Output "== against 8.8.8.8 explicitly =="
foreach ($h in @('api.kucoin.com','api.kraken.com')) {
  $r = Resolve-DnsName $h -Server 8.8.8.8 -ErrorAction SilentlyContinue
  if ($r) { Write-Output ("OK   " + $h) } else { Write-Output ("FAIL " + $h) }
}
