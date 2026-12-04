$start = Get-Date "2026-11-27 15:25:00"
$end   = Get-Date "2026-11-27 18:40:00"

Write-Output "===== WLAN-AutoConfig/Operational (8001/8002/8003/11004/11005 = connect/fail/disconnect/security) ====="
Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-WLAN-AutoConfig/Operational'; StartTime=$start; EndTime=$end} -ErrorAction SilentlyContinue |
  Where-Object { $_.Id -in 8001,8002,8003,11004,11005,11010 } |
  Sort-Object TimeCreated |
  ForEach-Object { "{0}  ID={1}  {2}" -f $_.TimeCreated.ToString("HH:mm:ss"), $_.Id, ($_.Message -replace "`r`n", " " ).Substring(0, [Math]::Min(110, $_.Message.Length)) }

Write-Output ""
Write-Output "===== System log: DNS-Client (1014 = resolution timeout) ====="
Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-DNS-Client'; StartTime=$start; EndTime=$end} -ErrorAction SilentlyContinue |
  Sort-Object TimeCreated |
  ForEach-Object { "{0}  ID={1}  {2}" -f $_.TimeCreated.ToString("HH:mm:ss"), $_.Id, ($_.Message -replace "`r`n", " ").Substring(0, [Math]::Min(140, $_.Message.Length)) }

Write-Output ""
Write-Output "===== System log: Tcpip + NDIS (adapter/link events) ====="
Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=$start; EndTime=$end} -ErrorAction SilentlyContinue |
  Where-Object { $_.ProviderName -match 'Tcpip|NDIS|Ncsi|Dhcp' } |
  Sort-Object TimeCreated |
  ForEach-Object { "{0}  {1}  ID={2}  {3}" -f $_.TimeCreated.ToString("HH:mm:ss"), $_.ProviderName, $_.Id, ($_.Message -replace "`r`n", " ").Substring(0, [Math]::Min(110, $_.Message.Length)) }

Write-Output ""
Write-Output "===== Kernel-Power / Kernel-General (sleep-wake proof) ====="
Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-Kernel-Power','Microsoft-Windows-Kernel-General'; StartTime=$start; EndTime=$end} -ErrorAction SilentlyContinue |
  Where-Object { $_.Id -in 42,107,1,12,13,46,50 } |
  Sort-Object TimeCreated |
  ForEach-Object { "{0}  {1}  ID={2}" -f $_.TimeCreated.ToString("HH:mm:ss"), $_.ProviderName, $_.Id }
Write-Output "(empty = no sleep/wake transitions in window)"
