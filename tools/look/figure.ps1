# figure.ps1 -Tag name -Views views.json -> .cache\look\shots\<tag>\*.jpg and <tag>.jpg, a contact sheet of one figure on a small stage; -Stage crowd: several people (crowd.gd).
param([string]$Tag, [string]$Views, [int]$TimeoutSec = 150, [int]$Cols = 3, [int]$Width = 800, [int]$WaitSec = 1500, [string]$Stage = "figure")
$root = (Resolve-Path "$PSScriptRoot/../..").Path.Replace("\","/")
$s = "$root/.cache/look"
$d = "$s\shots\$Tag"; New-Item -ItemType Directory -Force $d | Out-Null; Get-ChildItem $d -Filter *.jpg | Remove-Item -Confirm:$false
$env:LOOK_VIEWS = $Views.Replace('\','/')
$t0 = Get-Date
do {
	while ((Get-Process Godot*, DevSouls -ErrorAction SilentlyContinue) -and ((Get-Date) - $t0).TotalSeconds -lt $WaitSec) { Start-Sleep -Milliseconds 200 }
	$said = & "$PSScriptRoot/run.ps1" -Tag $Tag -Gpu -MaxGpuTemp 80 -TimeoutSec $TimeoutSec -Extra @('--windowed','--script',"tools/look/$Stage.gd",'--resolution','1280x720','--max-fps','20','--','--out',$d.Replace('\','/'))
} while ("$said" -match 'REFUSED: Godot' -and ((Get-Date) - $t0).TotalSeconds -lt $WaitSec)
$said
Get-Content "$s\out\$Tag.out.txt" | Select-String '^LOOK|shot done'
Get-Content "$s\out\$Tag.err.txt" | Select-String 'ERROR|error|WARNING' | Select-Object -First 14
$f = Get-ChildItem $d -Filter *.jpg | Sort-Object Name | ForEach-Object FullName
if ($f) { python "$PSScriptRoot/sheet.py" "$s\shots\$Tag.jpg" $Cols $Width $f }
