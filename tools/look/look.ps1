# look.ps1 -Tag name -Views views.json  -> shots\<tag>\*.jpg plus shots\<tag>.jpg contact sheet. Waits its turn for the one Godot slot.
param([string]$Tag, [string]$Views, [int]$TimeoutSec = 200, [int]$Cols = 3, [int]$Width = 800, [int]$WaitSec = 420)
$root = (Resolve-Path "$PSScriptRoot/../..").Path.Replace("\","/")
$s = "$root/.cache/look"
$d = "$s\shots\$Tag"; New-Item -ItemType Directory -Force $d | Out-Null; Get-ChildItem $d -Filter *.jpg | Remove-Item -Confirm:$false
$env:SHOT_STUDY = "$PSScriptRoot/look.gd".Replace('\','/'); $env:LOOK_VIEWS = $Views.Replace('\','/')
$t0 = Get-Date
while ((Get-Process Godot*, DevSouls -ErrorAction SilentlyContinue) -and ((Get-Date) - $t0).TotalSeconds -lt $WaitSec) { Start-Sleep 4 }
& "$PSScriptRoot/run.ps1" -Tag $Tag -Gpu -TimeoutSec $TimeoutSec -Extra @('--windowed','--script','tools/shot.gd','--resolution','1280x720','--max-fps','15','--','--out',$d.Replace('\','/'),'--frames','30')
Get-Content "$s\out\$Tag.out.txt" | Select-String '^LOOK|shot done'
Get-Content "$s\out\$Tag.err.txt" | Select-String 'ERROR|error' | Select-Object -First 12
$f = Get-ChildItem $d -Filter *.jpg | Sort-Object Name | ForEach-Object FullName
if ($f) { python "$PSScriptRoot/sheet.py" "$s\shots\$Tag.jpg" $Cols $Width $f }
