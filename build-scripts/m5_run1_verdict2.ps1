$log = "C:\Users\USER\computing  logic\gfeed-runs\m5_onyx_run1.log"
$raw = Get-Content $log -Raw
$entries = [regex]::Split($raw, "(?m)(?=^feeder: \d{4}/)")
$want = @(12,16,21,22,23,24,25,26,27,67,91,92,97,99,100)
Write-Output "===== FULL flattened text of every BELOW-QUORUM cycle ====="
foreach ($e in $entries) {
  if ($e -match "cycle (\d+) \(" -and ($want -contains [int]$Matches[1])) {
    $flat = ($e -replace "\s+", " ").Trim()
    Write-Output ("--- c" + $Matches[1] + " ---")
    Write-Output $flat.Substring(0, [Math]::Min(650, $flat.Length))
  }
}
Write-Output ""
Write-Output "===== ALSO: the 4 HEALTHY-but-SUBMIT-ERR cycles (46,55,87,93) ====="
$want2 = @(46,55,87,93)
foreach ($e in $entries) {
  if ($e -match "cycle (\d+) \(" -and ($want2 -contains [int]$Matches[1])) {
    $flat = ($e -replace "\s+", " ").Trim()
    Write-Output ("--- c" + $Matches[1] + " ---")
    Write-Output $flat.Substring(0, [Math]::Min(650, $flat.Length))
  }
}
Write-Output ""
Write-Output "===== Kernel-Power, 15:00-19:00 (empty = NO sleep/wake) ====="
$start = Get-Date "2026-11-27 15:00:00"; $end = Get-Date "2026-11-27 19:00:00"
Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-Kernel-Power'; StartTime=$start; EndTime=$end} -ErrorAction SilentlyContinue |
  ForEach-Object { "{0}  ID={1}" -f $_.TimeCreated.ToString('HH:mm:ss'), $_.Id }
Write-Output "(end Kernel-Power)"
Write-Output ""
Write-Output "===== System log, ALL providers/levels, around each isolated failure ====="
foreach ($w in @(@('15:47:00','15:51:00'), @('17:06:00','17:10:00'), @('17:41:00','17:47:00'), @('17:50:00','17:58:30'))) {
  $s = Get-Date ("2026-11-27 " + $w[0]); $e2 = Get-Date ("2026-11-27 " + $w[1])
  Write-Output ("--- window " + $w[0] + " to " + $w[1] + " ---")
  Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=$s; EndTime=$e2} -ErrorAction SilentlyContinue |
    Sort-Object TimeCreated |
    ForEach-Object { "{0}  L{1}  {2}  ID={3}" -f $_.TimeCreated.ToString('HH:mm:ss'), $_.Level, $_.ProviderName, $_.Id }
}
