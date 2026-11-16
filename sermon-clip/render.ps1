<#
Render the "Remembering" sequence of the open FilmCraft project to an MP4 (H.264 at the sequence's
own 1080x1920 / 29.97 size and rate; no frame-rate conversion).
  -Name    Short file name without extension, e.g. "good" (lowercase, one word is the habit).
  -OutDir  Default: G:\My Drive\GSBC\Videos\Remembering What\output\<current year>
  -Path    Full output path instead of -Name/-OutDir (used for test renders).
Refuses to overwrite an existing file. Prints JSON: path, bytes, seconds.
#>
param(
  [string]$Name,
  [string]$OutDir = (Join-Path 'G:\My Drive\GSBC\Videos\Remembering What\output' (Get-Date -Format 'yyyy')),
  [string]$Path
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\fc-lib.ps1"
if (-not $Path) {
  if (-not $Name) { throw 'Give -Name (short, e.g. "good") or -Path.' }
  New-Item -ItemType Directory -Force $OutDir | Out-Null
  $Path = Join-Path $OutDir "$Name.mp4"
}
if (Test-Path -LiteralPath $Path) { throw "Already exists: $Path (pick another name)" }
$proj = FcInspect project
$seq = ($proj.root.children | Where-Object { $_.name -eq 'Remembering' } | Select-Object -First 1).item
if (-not $seq) { throw 'No "Remembering" sequence in the open project.' }
Fx 'sequence.open' @{ item = $seq } | Out-Null
$sw = [Diagnostics.Stopwatch]::StartNew()
$preset = 'Match Source ' + [char]0x2013 + ' Adaptive High Bitrate'   # en dash; kept out of the file text for Windows PowerShell
$r = Fx 'file.exportMedia' @{ path = $Path; preset = $preset; sequence = $seq; range = 'entire'; wait = $true }
$ErrorActionPreference = 'Continue'
$dur = & ffprobe -v error -show_entries format=duration -of csv=p=0 $Path 2>$null
$ErrorActionPreference = 'Stop'
if (-not $dur) { throw "Export did not produce a playable file at $Path. Result: $($r | ConvertTo-Json -Compress -Depth 5)" }
[ordered]@{ path = $Path; bytes = (Get-Item -LiteralPath $Path).Length; duration = [double]$dur; renderSeconds = [math]::Round($sw.Elapsed.TotalSeconds, 1) } | ConvertTo-Json
