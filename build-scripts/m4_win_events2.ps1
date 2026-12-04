$ErrorActionPreference = 'SilentlyContinue'
Write-Host '=== FULL TEXT: DNS-Client 1014 warnings at 17:20:57 and 17:50:36 ==='
Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-DNS-Client'; Id=1014; StartTime=[datetime]'2026-11-26 17:15'; EndTime=[datetime]'2026-11-26 17:56'} |
  ForEach-Object { Write-Host ('--- ' + $_.TimeCreated + ' ---'); Write-Host $_.Message; Write-Host '' }

Write-Host '=== FULL TEXT: WLAN disconnect/fail events 17:20:51-17:22:37 ==='
Get-WinEvent -LogName 'Microsoft-Windows-WLAN-AutoConfig/Operational' -MaxEvents 300 |
  Where-Object { $_.TimeCreated -ge [datetime]'2026-11-26 17:20:45' -and $_.TimeCreated -le [datetime]'2026-11-26 17:22:40' -and $_.Id -in 8002,8003,11004,11005,8001 } |
  Sort-Object TimeCreated |
  ForEach-Object { Write-Host ('--- ' + $_.TimeCreated + ' id=' + $_.Id + ' ---'); $m = $_.Message; if ($m) { Write-Host ($m.Substring(0, [Math]::Min(400, $m.Length))) }; Write-Host '' }
