# arms.ps1 -Tag name [-Arms sword,bow|all] [-Views whole,grip,head,back,edge] [-Hour 10] [-Shade] [-Imported]
#   -> .cache\look\shots\<tag>\*.jpg and <tag>.jpg, a contact sheet of the built weapons on a turntable.
param([string]$Tag, [string]$Arms = "all", [string]$Views = "whole,grip,head", [string]$Hour = "10", [switch]$Shade, [switch]$Imported,
	[int]$TimeoutSec = 300, [int]$Cols = 3, [int]$Width = 800, [int]$WaitSec = 1500)
$root = (Resolve-Path "$PSScriptRoot/../..").Path.Replace("\","/")
$s = "$root/.cache/look"
$d = "$s\shots\$Tag"; New-Item -ItemType Directory -Force $d | Out-Null; Get-ChildItem $d -Filter *.jpg | Remove-Item -Confirm:$false
$env:ARMS = $Arms; $env:ARMS_VIEWS = $Views; $env:ARMS_HOUR = $Hour
$env:ARMS_SHADE = if ($Shade) { "1" } else { "" }; $env:ARMS_IMPORTED = if ($Imported) { "1" } else { "" }
$t0 = Get-Date
do {
	while ((Get-Process Godot*, DevSouls -ErrorAction SilentlyContinue) -and ((Get-Date) - $t0).TotalSeconds -lt $WaitSec) { Start-Sleep -Milliseconds 200 }
	$said = & "$PSScriptRoot/run.ps1" -Tag $Tag -Gpu -MaxGpuTemp 80 -TimeoutSec $TimeoutSec -Extra @('--windowed','--script','tools/look/arms.gd','--resolution','1280x720','--max-fps','20','--','--out',$d.Replace('\','/'))
} while ("$said" -match 'REFUSED: Godot' -and ((Get-Date) - $t0).TotalSeconds -lt $WaitSec)
$said
Get-Content "$s\out\$Tag.err.txt" | Select-String 'ERROR|error|WARNING' | Select-Object -First 14
$f = Get-ChildItem $d -Filter *.jpg | Sort-Object Name | ForEach-Object FullName
if ($f) { python "$PSScriptRoot/sheet.py" "$s\shots\$Tag.jpg" $Cols $Width $f }
