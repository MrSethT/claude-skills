<#
Download one section of a service in full HD from Mux's 1080p MP4 rendition (high.mp4), with handles.
  -PlaybackId  Public Mux playback ID of the service.
  -Start/-End  Section in the service, h:mm:ss(.fff) or seconds (from the transcript).
  -Handle      Extra frames kept before and after (default 90 = 3.003 s) so the edit can be slipped.
  -Out         Output file (default: %USERPROFILE%\Videos\Sermon Clips\<date> sermon section.mp4)
ffmpeg reads only the needed byte ranges of https://stream.mux.com/<id>/high.mp4 (no full download).
Video is re-encoded near-losslessly (CRF 12) at the source's own frame rate; no fps filter is used.
Prints JSON: file, sourceInFrames (the handle; where the section starts inside the file),
audioFrames (section length in frames at 30000/1001), seconds.
If high.mp4 isn't available (MP4 renditions not enabled yet), falls back to the HLS stream.
#>
param(
  [Parameter(Mandatory)][string]$PlaybackId,
  [Parameter(Mandatory)][string]$Start,
  [Parameter(Mandatory)][string]$End,
  [int]$Handle = 90,
  [string]$Out
)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
function ToSec([string]$t) { $s = 0.0; foreach ($x in $t.Split(':')) { $s = $s * 60 + [double]::Parse($x, $inv) }; $s }
$fps = 30000.0 / 1001.0
$startF = [int][math]::Round((ToSec $Start) * $fps)
$endF = [int][math]::Round((ToSec $End) * $fps)
$lenF = $endF - $startF
if ($lenF -le 0) { throw 'End must be after Start.' }
$ss = [math]::Max(0, $startF - $Handle) / $fps
$hIn = $startF - [math]::Max(0, $startF - $Handle)
$dur = ($hIn + $lenF + $Handle) / $fps
if (-not $Out) {
  $dir = Join-Path $env:USERPROFILE 'Videos\Sermon Clips'
  New-Item -ItemType Directory -Force $dir | Out-Null
  $tag = ($Start -replace '[:.]', '')
  $Out = Join-Path $dir ((Get-Date -Format 'yyyy-MM-dd') + " sermon section $tag.mp4")
}
$src = "https://stream.mux.com/$PlaybackId/high.mp4"
$ErrorActionPreference = 'Continue'
& curl.exe --silent --fail --head --output NUL $src
$haveMp4 = ($LASTEXITCODE -eq 0)
$vmap = '0:v:0'
if (-not $haveMp4) {
  # HLS lists one video stream per quality; ffmpeg's first is not the best, so map the tallest.
  $src = "https://stream.mux.com/$PlaybackId.m3u8"
  $hs = @(& ffprobe -v error -select_streams v -show_entries stream=height -of csv=p=0 $src 2>$null | Where-Object { $_ -match '^\d+' } | ForEach-Object { [int]($_ -replace '\D.*', '') })
  $best = 0; for ($i = 1; $i -lt $hs.Count; $i++) { if ($hs[$i] -gt $hs[$best]) { $best = $i } }
  $vmap = "0:v:$best"
}
& ffmpeg -hide_banner -loglevel error -y -ss $ss.ToString('0.######', $inv) -i $src -t $dur.ToString('0.######', $inv) `
  -map $vmap -map 0:a:0 -c:v libx264 -preset slow -crf 12 -pix_fmt yuv420p -c:a aac -b:a 320k -movflags +faststart $Out
$code = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
if ($code -ne 0) { throw "ffmpeg failed ($code) reading $src" }
[ordered]@{
  file = $Out; source = $src; sourceInFrames = $hIn; audioFrames = $lenF
  seconds = [math]::Round($lenF / $fps, 3); serviceStartFrame = $startF
} | ConvertTo-Json
