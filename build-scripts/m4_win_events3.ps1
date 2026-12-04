$ErrorActionPreference = 'SilentlyContinue'
$s = [datetime]'2026-11-26 19:27'
$e = [datetime]'2026-11-26 19:35'
Write-Host '=== SYSTEM log: ALL events 19:27-19:35 ==='
Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=$s; EndTime=$e} |
  Select-Object TimeCreated, Id, ProviderName, LevelDisplayName |
  Format-Table -AutoSize | Out-String -Width 200 | Write-Host
Write-Host '(empty = nothing logged)'

Write-Host '=== DNS-Client 1014 full text in window ==='
Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-DNS-Client'; Id=1014; StartTime=$s; EndTime=$e} |
  ForEach-Object { Write-Host ('--- ' + $_.TimeCreated + ' ---'); Write-Host $_.Message }
Write-Host '(empty = no DNS timeouts logged)'

Write-Host '=== WLAN operational events 19:27-19:35 ==='
Get-WinEvent -LogName 'Microsoft-Windows-WLAN-AutoConfig/Operational' -MaxEvents 100 |
  Where-Object { $_.TimeCreated -ge $s -and $_.TimeCreated -le $e } |
  Select-Object TimeCreated, Id, LevelDisplayName |
  Format-Table -AutoSize | Out-String -Width 200 | Write-Host
Write-Host '(empty = wifi stayed connected)'
