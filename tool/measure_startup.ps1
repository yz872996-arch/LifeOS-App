param(
[string]$Exe = "D:\dev\lifeos_app\app\build\windows\x64\runner\Release\LifeOS.exe",
  [int]$Runs = 3
)

$ErrorActionPreference = 'Stop'

Add-Type -Namespace Win32 -Name User32 -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
[DllImport("user32.dll", SetLastError = true)] public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam, uint flags, uint timeout, out IntPtr result);
'@

function Get-GpuEngines {
  param([int]$ProcessId)
  try {
    $samples = (Get-Counter '\GPU Engine(*)\Utilization Percentage' -ErrorAction Stop).CounterSamples
    $mine = $samples | Where-Object { $_.InstanceName -like "pid_$($ProcessId)_*" -and $_.CookedValue -gt 0 }
    if (-not $mine) { return @() }
    return $mine
  } catch {
    return @()
  }
}

for ($run = 1; $run -le $Runs; $run++) {
  Get-Process LifeOS -ErrorAction SilentlyContinue | Stop-Process -Force
  Start-Sleep -Milliseconds 800

  $sw = [Diagnostics.Stopwatch]::StartNew()
  $proc = Start-Process -FilePath $Exe -PassThru

  $hwnd = [IntPtr]::Zero
  $visibleAt = $null
  while ($sw.Elapsed.TotalSeconds -lt 30) {
    Start-Sleep -Milliseconds 20
    $proc.Refresh()
    if ($proc.HasExited) { break }
    if ($proc.MainWindowHandle -ne [IntPtr]::Zero) {
      $hwnd = $proc.MainWindowHandle
      if ([Win32.User32]::IsWindowVisible($hwnd)) { $visibleAt = $sw.Elapsed.TotalMilliseconds; break }
    }
  }

  $responsiveAt = $null
  if ($hwnd -ne [IntPtr]::Zero) {
    while ($sw.Elapsed.TotalSeconds -lt 30) {
      $out = [IntPtr]::Zero
      $ok = [Win32.User32]::SendMessageTimeout($hwnd, 0, [IntPtr]::Zero, [IntPtr]::Zero, 2, 200, [ref]$out)
      if ($ok -ne [IntPtr]::Zero) { $responsiveAt = $sw.Elapsed.TotalMilliseconds; break }
      Start-Sleep -Milliseconds 100
    }
  }

  Start-Sleep -Milliseconds 1200
  $engines = Get-GpuEngines -ProcessId $proc.Id
  $proc.Refresh()
  $workingSetMb = [math]::Round($proc.WorkingSet64 / 1MB, 0)

  $gpuSummary = if ($engines.Count -gt 0) {
    ($engines | Group-Object { ($_.InstanceName -split '_')[1..2] -join '_' } |
      ForEach-Object { "$($_.Name)=$([math]::Round(($_.Group | Measure-Object CookedValue -Sum).Sum,1))%" }) -join ', '
  } else { 'no engine samples above 0' }

  [pscustomobject]@{
    Run                = $run
    WindowVisibleMs    = if ($visibleAt) { [math]::Round($visibleAt, 0) } else { 'timeout' }
    ResponsiveMs       = if ($responsiveAt) { [math]::Round($responsiveAt, 0) } else { 'timeout' }
    WorkingSetMb       = $workingSetMb
    GpuEngines         = $gpuSummary
  } | Format-List | Out-String | Write-Host
}
