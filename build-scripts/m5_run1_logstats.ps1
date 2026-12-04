$log = "C:\Users\USER\computing  logic\gfeed-runs\m5_onyx_run1.log"
$lines = Get-Content $log
Write-Output ("total lines: " + $lines.Count)

$cycles = @()
$others = @()
foreach ($ln in $lines) {
  if ($ln -match '^feeder: (\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2}) cycle (\d+) \(([\w-]+)') {
    $cycles += [pscustomobject]@{ Time=[datetime]::ParseExact($Matches[1],'yyyy/MM/dd HH:mm:ss',$null); Num=[int]$Matches[2]; Status=$Matches[3]; Line=$ln }
  } else {
    $others += $ln
  }
}
Write-Output ("cycle lines: " + $cycles.Count + "   non-cycle lines: " + $others.Count)
Write-Output "--- ALL non-cycle lines (first 110 chars) ---"
$others | ForEach-Object { $_.Substring(0,[Math]::Min(110,$_.Length)) }

$healthy = ($cycles | Where-Object { $_.Status -eq 'HEALTHY' }).Count
Write-Output ("HEALTHY: $healthy   non-HEALTHY: " + ($cycles.Count - $healthy))
$cycles | Where-Object { $_.Status -ne 'HEALTHY' } | ForEach-Object { "  cycle " + $_.Num + " " + $_.Status + " @ " + $_.Time.ToString('HH:mm:ss') }

Write-Output "--- per-source outcome counts across cycle lines ---"
foreach ($src in 'kucoin','kraken','coingecko') {
  $ok = ($cycles | Where-Object { $_.Line -match ('{0} \$0\.' -f $src) }).Count
  $fe = ($cycles | Where-Object { $_.Line -match ('{0} FETCH-ERR' -f $src) }).Count
  $se = ($cycles | Where-Object { $_.Line -match ('{0} SUBMIT-ERR' -f $src) }).Count
  Write-Output ("  ${src}: ok=$ok fetchErr=$fe submitErr=$se")
}

Write-Output "--- cycle lines containing FETCH-ERR or SUBMIT-ERR (first 160 chars) ---"
$errCycles = $cycles | Where-Object { $_.Line -match 'FETCH-ERR|SUBMIT-ERR' }
Write-Output ("count: " + $errCycles.Count)
$errCycles | ForEach-Object { "  c" + $_.Num + " @" + $_.Time.ToString('HH:mm:ss') + ": " + $_.Line.Substring(0,[Math]::Min(160,$_.Line.Length)) }

Write-Output "--- numbering + monotonicity ---"
$seqOK = $true
for ($i=1; $i -lt $cycles.Count; $i++) { if ($cycles[$i].Num -ne $cycles[$i-1].Num + 1) { $seqOK=$false; Write-Output ("  numbering jump: " + $cycles[$i-1].Num + " -> " + $cycles[$i].Num) } }
Write-Output ("cycle numbers contiguous 1.." + $cycles[-1].Num + ": $seqOK")
$monoOK = $true
for ($i=1; $i -lt $cycles.Count; $i++) { if ($cycles[$i].Time -le $cycles[$i-1].Time) { $monoOK=$false; Write-Output ("  NON-MONOTONIC at cycle " + $cycles[$i].Num) } }
Write-Output ("timestamps strictly increasing: $monoOK")

Write-Output "--- gaps ---"
$maxGap = [timespan]::Zero; $maxAt = ""
$gaps = @()
for ($i=1; $i -lt $cycles.Count; $i++) {
  $d = $cycles[$i].Time - $cycles[$i-1].Time
  $gaps += $d
  if ($d -gt $maxGap) { $maxGap = $d; $maxAt = ("c" + $cycles[$i-1].Num + "->c" + $cycles[$i].Num + " (" + $cycles[$i-1].Time.ToString('HH:mm:ss') + " -> " + $cycles[$i].Time.ToString('HH:mm:ss') + ")") }
}
$sorted = $gaps | Sort-Object
Write-Output ("min: " + [int]$sorted[0].TotalSeconds + "s   median: " + [int]$sorted[[int]($sorted.Count/2)].TotalSeconds + "s   max: " + [int]$maxGap.TotalSeconds + "s at $maxAt")
Write-Output "--- every gap > 180s ---"
for ($i=1; $i -lt $cycles.Count; $i++) {
  $d = $cycles[$i].Time - $cycles[$i-1].Time
  if ($d.TotalSeconds -gt 180) { "  c" + $cycles[$i-1].Num + "->c" + $cycles[$i].Num + ": " + [int]$d.TotalSeconds + "s  (" + $cycles[$i-1].Time.ToString('HH:mm:ss') + " -> " + $cycles[$i].Time.ToString('HH:mm:ss') + ")" }
}
$span = $cycles[-1].Time - $cycles[0].Time
Write-Output ("span cycle1->last: " + $span.ToString() + "   (criterion: >= 3:00:00 continuous)")
$startLine = ($lines | Where-Object { $_ -match ' start: ' } | Select-Object -First 1)
if ($startLine -match '^feeder: (\S+ \S+) start:') {
  $st = [datetime]::ParseExact($Matches[1],'yyyy/MM/dd HH:mm:ss',$null)
  Write-Output ("start line ts: " + $st.ToString('HH:mm:ss') + "   span start->last cycle: " + ($cycles[-1].Time - $st).ToString())
}
