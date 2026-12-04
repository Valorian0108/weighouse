# Elevated DNS set — runs as admin, logs result to m5_dns_elevated.log
$log = "C:\Users\USER\computing  logic\m5_dns_elevated.log"
$out = @()
$a = Get-NetAdapter -Name 'Wi-Fi'
Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses ("1.1.1.1","8.8.8.8")
$new = Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4
$out += ("new DNS: [" + ($new.ServerAddresses -join ', ') + "]")
ipconfig /flushdns | Out-Null
foreach ($h in @('api.kucoin.com','api.kraken.com','api.coingecko.com')) {
  $r = Resolve-DnsName $h -ErrorAction SilentlyContinue
  if ($r) { $out += ("OK   " + $h) } else { $out += ("FAIL " + $h) }
}
$out | Out-File -FilePath $log -Encoding ascii
