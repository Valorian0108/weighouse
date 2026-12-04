# Set Windows DNS to 1.1.1.1 / 8.8.8.8 on active adapters.
# Saves previous config to m5_dns_rollback.txt for reversal.
$rollback = @()
$adapters = Get-NetAdapter | Where-Object { $_.Status -eq 'Up' }
foreach ($a in $adapters) {
  $cur = Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue
  $rollback += ("{0}|{1}|{2}" -f $a.Name, $a.ifIndex, ($cur.ServerAddresses -join ','))
  Write-Output ("Adapter: " + $a.Name + " (ifIndex " + $a.ifIndex + ") old DNS: [" + ($cur.ServerAddresses -join ', ') + "]")
  Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses ("1.1.1.1","8.8.8.8")
  $new = Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4
  Write-Output ("  new DNS: [" + ($new.ServerAddresses -join ', ') + "]")
}
$rollback | Out-File -FilePath "C:\Users\USER\computing  logic\m5_dns_rollback.txt" -Encoding ascii
Write-Output "rollback saved to m5_dns_rollback.txt"

ipconfig /flushdns | Out-Null
Write-Output "== verify Windows resolution =="
foreach ($h in @('api.kucoin.com','api.kraken.com','api.coingecko.com','rpc.onyx.testnets.gno.land')) {
  $r = Resolve-DnsName $h -ErrorAction SilentlyContinue
  if ($r) { Write-Output ("OK   " + $h) } else { Write-Output ("FAIL " + $h) }
}
