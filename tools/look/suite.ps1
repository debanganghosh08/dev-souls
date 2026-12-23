param([string]$Tag="suite",[int]$TimeoutSec=600)
$root = (Resolve-Path "$PSScriptRoot/../..").Path.Replace("\","/")
$s = "$root/.cache/look"; New-Item -ItemType Directory -Force "$s/out" | Out-Null
$exe = if ($env:GODOT_EXE) { $env:GODOT_EXE } else { (Get-ChildItem "$env:LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine*/Godot_v4*_console.exe" | Select-Object -Last 1).FullName }
if (Get-Process Godot*, DevSouls -ErrorAction SilentlyContinue) { "REFUSED: Godot or the game is running"; exit 9 }
$keep = $env:APPDATA; $masks = @(0x0F, 0xF0); $ps = @(); $t0 = Get-Date
foreach ($k in 0,1) {
	$env:APPDATA = "$s\appdata_$k"; New-Item -ItemType Directory -Force $env:APPDATA | Out-Null
	$env:SHARDS = "2"; $env:SHARD = "$k"
	$p = Start-Process -FilePath $exe -ArgumentList @("--path",$root,"--headless","--script","$PSScriptRoot/shard.gd") -RedirectStandardOutput "$s\out\$Tag.$k.out.txt" -RedirectStandardError "$s\out\$Tag.$k.err.txt" -PassThru -WindowStyle Hidden
	$null = $p.Handle; Start-Sleep -Milliseconds 700
	$ps += ,@($p, $masks[$k])
	foreach ($q in @($p.Id) + @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($p.Id)" | ForEach-Object ProcessId)) { try { $g = Get-Process -Id $q; $g.PriorityClass = "BelowNormal"; $g.ProcessorAffinity = [IntPtr]$masks[$k] } catch {} }
}
$env:APPDATA = $keep; Remove-Item Env:SHARDS, Env:SHARD
foreach ($x in $ps) { $left = $TimeoutSec - ((Get-Date) - $t0).TotalSeconds; if (-not $x[0].WaitForExit([int]([math]::Max(1,$left) * 1000))) { "KILLED: timeout"; taskkill /T /F /PID $x[0].Id | Out-Null } }
"seconds {0:N0}" -f ((Get-Date) - $t0).TotalSeconds
Get-Content "$s\out\$Tag.*.out.txt" | Select-String '^SHARD|^PASS|  FAIL|[1-9]\d* failed' | ForEach-Object Line
"script errors: " + (Select-String -Path "$s\out\$Tag.*.txt" -Pattern 'SCRIPT ERROR').Count
