# Capped Godot runner. One Godot at a time, BelowNormal, limited cores, hard timeout, and a private
# APPDATA so user:// (the owner's save, settings, logs) is never touched by a test, probe or screenshot.
param(
	[string]$Tag = "run",
	[string[]]$Extra = @("--script", "tests/run_tests.gd"),
	[int]$TimeoutSec = 900,
	[int64]$Affinity = 0xFF,
	[int]$MaxGpuTemp = 82,
	[int]$MinFreeGB = 4,
	[switch]$Gpu
)
$root = (Resolve-Path "$PSScriptRoot/../..").Path.Replace("\","/")
$here = "$root/.cache/look"
$out = Join-Path $here "out"; New-Item -ItemType Directory -Force $out | Out-Null
$private = Join-Path $here "appdata"; New-Item -ItemType Directory -Force $private | Out-Null
$exe = if ($env:GODOT_EXE) { $env:GODOT_EXE } else { (Get-ChildItem "$env:LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine*/Godot_v4*_console.exe" | Select-Object -Last 1).FullName }
if (Get-Process Godot*, DevSouls -ErrorAction SilentlyContinue) { Write-Output "REFUSED: Godot or the game is already running"; exit 9 }
$free = (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB
if ($free -lt $MinFreeGB) { Write-Output ("REFUSED: only {0:N1} GB RAM free" -f $free); exit 9 }
$argv = @("--path", $root)
if (-not $Gpu) { $argv += "--headless" }
$argv += $Extra
$o = Join-Path $out "$Tag.out.txt"; $e = Join-Path $out "$Tag.err.txt"
$saved = $env:APPDATA
$env:APPDATA = $private
try { $p = Start-Process -FilePath $exe -ArgumentList $argv -RedirectStandardOutput $o -RedirectStandardError $e -PassThru -WindowStyle Hidden }
finally { $env:APPDATA = $saved }
$null = $p.Handle
try { $p.PriorityClass = "BelowNormal"; $p.ProcessorAffinity = [IntPtr]$Affinity } catch {}
$t0 = Get-Date; $why = "exit"; $peak = 0; $hot = 0
while (-not $p.HasExited) {
	Start-Sleep -Milliseconds 1500
	# The console exe starts the real one as a child: cap that too.
	foreach ($g in Get-Process Godot* -ErrorAction SilentlyContinue) { try { $g.PriorityClass = "BelowNormal"; $g.ProcessorAffinity = [IntPtr]$Affinity } catch {} }
	if ($Gpu) {
		$t = [int](nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader)
		if ($t -gt $peak) { $peak = $t }
		if ($t -ge $MaxGpuTemp) { $hot++ } else { $hot = 0 }
		if ($hot -ge 3) { $why = "KILLED: GPU at $t C"; taskkill /T /F /PID $p.Id | Out-Null; break }
	}
	if (((Get-Date) - $t0).TotalSeconds -gt $TimeoutSec) { $why = "KILLED: timeout"; taskkill /T /F /PID $p.Id | Out-Null; break }
}
$p.WaitForExit()
"{0} code={1} seconds={2:N0} peakGpuC={3}" -f $why, $p.ExitCode, ((Get-Date) - $t0).TotalSeconds, $peak
