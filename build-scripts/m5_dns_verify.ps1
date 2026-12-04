Write-Output "== Windows adapter DNS now =="
(Get-DnsClientServerAddress -InterfaceIndex 12 -AddressFamily IPv4).ServerAddresses
Write-Output "== Windows resolution =="
foreach ($h in @('api.kucoin.com','api.kraken.com','api.coingecko.com','rpc.onyx.testnets.gno.land')) {
  $r = Resolve-DnsName $h -ErrorAction SilentlyContinue
  if ($r) { Write-Output ("OK   " + $h) } else { Write-Output ("FAIL " + $h) }
}
Write-Output "== WSL curl reachability (5s each) =="
wsl -e bash -c "for u in 'https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=GNOT-USDT' 'https://api.kraken.com/0/public/Ticker?pair=GNOTUSD' 'https://api.coingecko.com/api/v3/simple/price?ids=gno-land&vs_currencies=usd'; do printf '%s -> ' `"`$u`"; curl -sS -m 8 `"`$u`" 2>&1 | head -c 120; echo; done"
