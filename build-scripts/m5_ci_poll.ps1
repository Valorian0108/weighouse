# Poll CI for commit 91c3b65 on the_waag until conclusion (max ~5 min). Prints run id/status/conclusion only.
$ErrorActionPreference = "Stop"
$credInput = "protocol=https`nhost=github.com`n"
$cred = $credInput | git credential fill
$token = ($cred | Select-String "^password=" ).ToString().Substring(9)
$h = @{ Authorization = "token $token"; "User-Agent" = "ci-check" }
for ($i = 0; $i -lt 15; $i++) {
  Start-Sleep -Seconds 20
  $r = Invoke-RestMethod -Uri "https://api.github.com/repos/Valorian0108/the_waag/actions/runs?per_page=3" -Headers $h
  $run = $r.workflow_runs | Where-Object { $_.head_sha -like "91c3b65*" } | Select-Object -First 1
  if ($run) {
    Write-Output ("run " + $run.id + " status=" + $run.status + " conclusion=" + $run.conclusion)
    if ($run.conclusion) { break }
  } else {
    Write-Output ("poll $i : no run yet for 91c3b65")
  }
}
Write-Output "CI_POLL_DONE"
