param(
[string]$Exe = "D:\dev\lifeos_app\app\build\windows\x64\runner\Release\LifeOS.exe",
  [int]$Seconds = 150,
  [string]$Label = "run"
)

$ErrorActionPreference = 'Stop'
$start = Get-Date
$proc = Start-Process -FilePath $Exe -PassThru
$exitCode = $null
$lastWs = 0
for ($i = 0; $i -lt $Seconds; $i++) {
  Start-Sleep -Seconds 1
  $proc.Refresh()
  if ($proc.HasExited) { $exitCode = $proc.ExitCode; break }
  $lastWs = [math]::Round($proc.WorkingSet64 / 1MB, 0)
}
$elapsed = [math]::Round(((Get-Date) - $start).TotalSeconds, 0)
if ($exitCode -ne $null) {
  Write-Host "[$Label] EXITED after ${elapsed}s  code=0x$('{0:X8}' -f $exitCode)"
} else {
  Write-Host "[$Label] alive after ${elapsed}s  ws=${lastWs}MB  pid=$($proc.Id)"
}
