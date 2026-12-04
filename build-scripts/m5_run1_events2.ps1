Write-Output "===== NetworkProfile + all System Warning/Error events, whole run window ====="
$start = Get-Date "2026-11-27 15:25:00"
$end   = Get-Date "2026-11-27 18:40:00"

Write-Output "--- Microsoft-Windows-NetworkProfile (10000 connect / 10001 disconnect) ---"
Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-NetworkProfile/Operational'; StartTime=$start; EndTime=$end} -ErrorAction SilentlyContinue |
  Sort-Object TimeCreated |
  ForEach-Object { "{0}  ID={1}  {2}" -f $_.TimeCreated.ToString("HH:mm:ss"), $_.Id, ($_.Message -replace "`r`n", " ").Substring(0, [Math]::Min(100, $_.Message.Length)) }

Write-Output ""
Write-Output "--- ANY System-log Warning/Error/Critical, whole window (bot-side exclusions: we look for network stack providers) ---"
Get-WinEvent -FilterHashtable @{LogName='System'; Level=1,2,3; StartTime=$start; EndTime=$end} -ErrorAction SilentlyContinue |
  Sort-Object TimeCreated |
  ForEach-Object { "{0}  L{1}  {2}  ID={3}  {4}" -f $_.TimeCreated.ToString("HH:mm:ss"), $_.Level, $_.ProviderName, $_.Id, (($_.Message -replace "`r`n", " ") -replace "\s+", " ").Substring(0, [Math]::Min(120, ($_.Message -replace "`r`n", " ").Length)) }

Write-Output ""
Write-Output "--- focus: big cluster window 16:00-16:20, ANY log, ANY provider, ALL levels ---"
$s2 = Get-Date "2026-11-27 16:00:00"; $e2 = Get-Date "2026-11-27 16:20:00"
Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=$s2; EndTime=$e2} -ErrorAction SilentlyContinue |
  Sort-Object TimeCreated |
  ForEach-Object { "{0}  L{1}  {2}  ID={3}" -f $_.TimeCreated.ToString("HH:mm:ss"), $_.Level, $_.ProviderName, $_.Id }
Write-Output "(if empty: Windows recorded NOTHING during the 11-minute cluster)"
