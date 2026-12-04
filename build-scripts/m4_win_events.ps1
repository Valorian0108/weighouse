$ErrorActionPreference = 'SilentlyContinue'
$s  = [datetime]'2026-11-26 17:15'
$e  = [datetime]'2026-11-26 17:56'
$t1s = [datetime]'2026-11-26 17:20'; $t1e = [datetime]'2026-11-26 17:23'
$t2s = [datetime]'2026-11-26 17:49'; $t2e = [datetime]'2026-11-26 17:52'

Write-Host '=== SYSTEM LOG: critical/error/warning 17:15-17:56 ==='
Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=$s; EndTime=$e; Level=@(1,2,3)} |
  Select-Object TimeCreated, Id, ProviderName, LevelDisplayName |
  Format-Table -AutoSize | Out-String -Width 200 | Write-Host
Write-Host '(empty = no errors/warnings logged)'

Write-Host '=== WLAN-AutoConfig operational log in window ==='
Get-WinEvent -LogName 'Microsoft-Windows-WLAN-AutoConfig/Operational' -MaxEvents 300 |
  Where-Object { $_.TimeCreated -ge $s -and $_.TimeCreated -le $e } |
  Select-Object TimeCreated, Id, LevelDisplayName |
  Format-Table -AutoSize | Out-String -Width 200 | Write-Host
Write-Host '(empty = no wifi connect/roam/disconnect events)'

Write-Host '=== SYSTEM LOG: ALL events, tight window around blip 1 (17:20-17:23) ==='
Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=$t1s; EndTime=$t1e} |
  Select-Object TimeCreated, Id, ProviderName |
  Format-Table -AutoSize | Out-String -Width 200 | Write-Host

Write-Host '=== SYSTEM LOG: ALL events, tight window around blip 2 (17:49-17:52) ==='
Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=$t2s; EndTime=$t2e} |
  Select-Object TimeCreated, Id, ProviderName |
  Format-Table -AutoSize | Out-String -Width 200 | Write-Host

Write-Host '=== network adapter link-state events (any provider with Netwtw/e1000/Realtek/NDIS) 17:15-17:56 ==='
Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=$s; EndTime=$e} |
  Where-Object { $_.ProviderName -match 'Netwtw|NDIS|e1d|Realtek|Dhcp|Tcpip|NetBT|vmcompute|Hyper-V|Lxss|WSL' } |
  Select-Object TimeCreated, Id, ProviderName, LevelDisplayName |
  Format-Table -AutoSize | Out-String -Width 200 | Write-Host
Write-Host '(empty = nothing network/WSL-related logged at all)'
