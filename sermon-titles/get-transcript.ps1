<#
Download a Mux text track (WebVTT) and write a compact, timestamped transcript.
  -Url        Full .vtt URL (https://stream.mux.com/<playback id>/text/<track id>.vtt), or
  -PlaybackId + -TrackId
  -OutDir     Where to save (default: %TEMP%\sermon-transcripts\<playback id>)
  -BlockSec   Merge cues into lines of about this many seconds (default 15)
Writes transcript.vtt (raw) and transcript.txt, one line per block:  [h:mm:ss] text
Prints one JSON object: vtt, txt, cues, lines, first, last.
#>
param(
  [string]$Url,
  [string]$PlaybackId,
  [string]$TrackId,
  [string]$OutDir,
  [int]$BlockSec = 15
)
$ErrorActionPreference = 'Stop'
if (-not $Url) {
  if (-not ($PlaybackId -and $TrackId)) { throw 'Give -Url, or -PlaybackId and -TrackId.' }
  $Url = "https://stream.mux.com/$PlaybackId/text/$TrackId.vtt"
}
if (-not $PlaybackId -and $Url -match 'stream\.mux\.com/([^/]+)/text/') { $PlaybackId = $Matches[1] }
if (-not $OutDir) { $OutDir = Join-Path $env:TEMP "sermon-transcripts\$PlaybackId" }
New-Item -ItemType Directory -Force $OutDir | Out-Null
$vttPath = Join-Path $OutDir 'transcript.vtt'
$txtPath = Join-Path $OutDir 'transcript.txt'

& curl.exe --silent --show-error --fail --retry 3 --globoff -o $vttPath $Url
if ($LASTEXITCODE -ne 0) { throw "Download failed (curl exit $LASTEXITCODE): $Url" }

function ToSec([string]$t) {
  $s = 0.0
  foreach ($x in $t.Split(':')) { $s = $s * 60 + [double]::Parse($x, [Globalization.CultureInfo]::InvariantCulture) }
  $s
}
function Fmt([double]$s) {
  $n = [int][math]::Floor($s)
  '{0}:{1:00}:{2:00}' -f [math]::Floor($n / 3600), [math]::Floor(($n % 3600) / 60), ($n % 60)
}

$cues = New-Object System.Collections.Generic.List[object]
$lines = [IO.File]::ReadAllLines($vttPath)
for ($i = 0; $i -lt $lines.Length; $i++) {
  if ($lines[$i] -match '^\s*([\d:.]+)\s*-->\s*([\d:.]+)') {
    $start = ToSec $Matches[1]; $end = ToSec $Matches[2]
    $text = @(); $i++
    while ($i -lt $lines.Length -and $lines[$i].Trim() -ne '') { $text += $lines[$i].Trim(); $i++ }
    $t = (($text -join ' ') -replace '<[^>]+>', '').Trim()
    if ($t) { $cues.Add([pscustomobject]@{ start = $start; end = $end; text = $t }) }
  }
}
if ($cues.Count -eq 0) { throw "No cues found in $vttPath" }

$out = New-Object System.Collections.Generic.List[string]
$bStart = $cues[0].start; $buf = @()
foreach ($c in $cues) {
  if ($buf.Count -and ($c.start - $bStart) -ge $BlockSec) {
    $out.Add("[$(Fmt $bStart)] $($buf -join ' ')"); $buf = @(); $bStart = $c.start
  }
  $buf += $c.text
}
if ($buf.Count) { $out.Add("[$(Fmt $bStart)] $($buf -join ' ')") }
[IO.File]::WriteAllLines($txtPath, $out, (New-Object Text.UTF8Encoding $false))

[ordered]@{
  vtt = $vttPath; txt = $txtPath; cues = $cues.Count; lines = $out.Count
  first = Fmt $cues[0].start; last = Fmt $cues[$cues.Count - 1].end
} | ConvertTo-Json
