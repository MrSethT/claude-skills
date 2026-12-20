<#
Horizontal face tracking for the sermon clip, in two phases with a review in between:
  -Phase track   Track the preacher's face in EffectCraft (MediaPipe face model) as an ellipse mask
                 that follows the face on the section layer, in a comp named "facetrack". Leaves it
                 open in the bridged EffectCraft window for the user to scrub and fix (move or delete
                 mask keyframes), and saves it to %TEMP%\sermon-facetrack\track.ecproj.
  -Phase apply   Read the mask path back from EffectCraft (with the user's fixes), smooth the
                 horizontal path, and write it as Motion position keyframes on the sermon clip (V2)
                 of the "Remembering" sequence in FilmCraft. Vertical framing and scale are untouched.
Parameters:
  -Video           The section file loaded into FilmCraft (get-section.ps1's file).
  -SourceInFrames  Where the clip starts inside -Video (the handle, usually 90).
  -Frames          Sermon picture length on the timeline (audioFrames + 30).
  -SmoothFrames    apply: moving-average window (default 45 = 1.5 s); bigger = calmer camera.
  -KeyEvery        apply: keyframe spacing in frames (default 6).
  -FaceX           apply: where the face should sit horizontally in the 1080-wide frame (default 540).
  -Scale/-PosY     apply: must match remembering.ps1's -Scale and -Position y (default 178, 960).
  -MaskRect        track: starting mask in source pixels [x,y,w,h] (default around the pulpit face).
Needs EffectCraft running with its bridge on 9877 (/effectcraft); apply also needs FilmCraft on 9878.
Prints JSON. track: trackedFrames, coverage, gaps (frame ranges with no face), effectcraftProject.
apply: keyframes written, sermon clip id, coverage, faceXRange.
#>
param(
  [Parameter(Mandatory)][ValidateSet('track', 'apply')][string]$Phase,
  [Parameter(Mandatory)][string]$Video,
  [int]$SourceInFrames = 90,
  [Parameter(Mandatory)][int]$Frames,
  [int]$SmoothFrames = 45,
  [int]$KeyEvery = 6,
  [double]$FaceX = 540,
  [double[]]$MaskRect = @(760, 160, 300, 300),
  [double]$Scale = 178,
  [double]$PosY = 960
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\fc-lib.ps1"
$ec = 'C:\Program Files\EffectCraft\effectcraft-cli.exe'
$Video = (Resolve-Path -LiteralPath $Video).Path
$work = Join-Path $env:TEMP 'sermon-facetrack'; New-Item -ItemType Directory -Force $work | Out-Null
$proj = Join-Path $work 'track.ecproj'
$fps = 30000.0 / 1001.0
$total = $SourceInFrames + $Frames

function EcRun($steps) {
  $f = Join-Path $work 'steps.jsonl'
  ($steps | ForEach-Object { $_ | ConvertTo-Json -Depth 8 -Compress }) -join "`n" | Out-File $f -Encoding ascii
  $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $out = & $ec --bridge 9877 run --commands $f 2>&1 | Out-String
  $code = $LASTEXITCODE; $ErrorActionPreference = $old
  if ($code -ne 0) { throw "EffectCraft run failed: $out" }
  $out
}
function EcKeys() {
  # mask-path keyframes of comp "facetrack": source frame -> mean x of the mask vertices
  $jsx = Join-Path $work 'read.jsx'
  @"
var comp = null;
for (var i = 1; i <= app.project.numItems; i++) { var it = app.project.item(i); if (it instanceof CompItem && it.name == "facetrack") comp = it; }
if (comp == null) { writeLn("NOCOMP"); } else {
var m = comp.layer(1).mask(1).maskPath; var out = [];
for (var k = 1; k <= m.numKeys; k++) { var v = m.keyValue(k).vertices; var sx = 0; for (var j = 0; j < v.length; j++) sx += v[j][0];
  out.push(Math.round(m.keyTime(k) / comp.frameDuration) + "," + (sx / v.length).toFixed(2)); }
writeLn(out.join(";")); }
"@ | Out-File $jsx -Encoding ascii
  $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $o = (& $ec --bridge 9877 script $jsx 2>&1 | Out-String).Trim()
  $ErrorActionPreference = $old
  if ($o -match 'NOCOMP') { return $null }
  $map = @{}
  foreach ($p in ($o -split ';')) { $a = $p.Split(','); if ($a.Count -eq 2 -and $a[0] -match '^\d+$') { $map[[int]$a[0]] = [double]::Parse($a[1], [Globalization.CultureInfo]::InvariantCulture) } }
  $map
}
function Gaps($track) {
  # frame ranges (timeline frames of the clip) with no tracked face
  $g = @(); $inGap = $false; $g0 = 0
  for ($f = 0; $f -lt $Frames; $f++) {
    $has = $track.ContainsKey($f + $SourceInFrames)
    if (-not $has -and -not $inGap) { $inGap = $true; $g0 = $f }
    if ($has -and $inGap) { $inGap = $false; if ($f - $g0 -ge 6) { $g += "$g0-$($f - 1)" } }
  }
  if ($inGap -and $Frames - $g0 -ge 6) { $g += "$g0-$($Frames - 1)" }
  , $g
}

if ($Phase -eq 'track') {
  # 1. EffectCraft: comp with the section and a face mask, MediaPipe model
  EcRun @(
    @{ command = 'face.model.download'; params = @{ id = 'mediapipe-face'; wait = $true } },
    @{ command = 'face.model.select'; params = @{ id = 'mediapipe-face'; wait = $true } },
    @{ command = 'file.closeProject'; params = @{} },
    @{ command = 'file.import'; params = @{ paths = @($Video) } },
    @{ command = 'comp.new'; params = @{ name = 'facetrack'; width = 1920; height = 1080; frameRate = 29.97; duration = ($total + 2) / $fps; open = $true } },
    @{ command = 'layer.addItem'; params = @{ item = (Split-Path $Video -Leaf); time = 0 } },
    @{ command = 'layer.addMask'; params = @{ layer = 1; shape = 'ellipse'; rect = $MaskRect } }
  ) | Out-Null
  # 2. Track forward from the clip start; when the tracker loses the face, resume a little later
  $start = $SourceInFrames; $tries = 0; $track = @{}
  while ($start -lt $total - 5 -and $tries -lt 40) {
    $tries++
    try {
      EcRun @(@{ command = 'track.mask'; params = @{ layer = 1; mask = 1; method = 'faceOutline'; direction = 'forward'; start = ($start / $fps); end = ($total / $fps); wait = $true } },
              @{ command = 'jobs.wait'; params = @{} }) | Out-Null
    } catch { if ("$_" -match "layer's end") { break } else { throw } }   # tracked to the end already
    $track = EcKeys
    $last = ($track.Keys | Where-Object { $_ -ge $start } | Measure-Object -Maximum).Maximum
    $start = if ($last) { [int]$last + 1 } else { $start + 15 }
  }
  # leave the playhead at the clip start so the user's review begins at the right place
  EcRun @(@{ command = 'file.saveAs'; params = @{ path = $proj } },
          @{ command = 'time.set'; params = @{ frame = $SourceInFrames } }) | Out-Null
  $have = @($track.Keys | Where-Object { $_ -ge $SourceInFrames -and $_ -lt $total }).Count
  [ordered]@{
    phase = 'track'; trackedFrames = $have; coverage = [math]::Round($have / $Frames, 3); trackerRuns = $tries
    gaps = (Gaps $track); clipStartsAtSeconds = [math]::Round($SourceInFrames / $fps, 3)
    effectcraftProject = $proj
  } | ConvertTo-Json
  return
}

# ---- apply ----
$track = EcKeys
if ($null -eq $track) {
  EcRun @(@{ command = 'file.open'; params = @{ path = $proj } }) | Out-Null
  $track = EcKeys
}
if ($null -eq $track) { throw "No 'facetrack' comp in EffectCraft and $proj could not be opened; run -Phase track first." }
EcRun @(@{ command = 'file.save'; params = @{} }) | Out-Null   # keep the user's fixes

# 3. Per-frame face x on the clip's timeline (hold through gaps), then smooth
$xs = New-Object double[] $Frames; $have = 0; $prev = $null
$firstKnown = ($track.Keys | Where-Object { $_ -ge $SourceInFrames } | Sort-Object | Select-Object -First 1)
if ($null -eq $firstKnown) { throw 'The face was never found in the section; reframe by hand.' }
for ($f = 0; $f -lt $Frames; $f++) {
  $sf = $f + $SourceInFrames
  if ($track.ContainsKey($sf)) { $prev = $track[$sf]; $have++ }
  $xs[$f] = if ($null -ne $prev) { $prev } else { $track[$firstKnown] }
}
$half = [int][math]::Floor($SmoothFrames / 2); $sm = New-Object double[] $Frames
for ($f = 0; $f -lt $Frames; $f++) {
  $a = [math]::Max(0, $f - $half); $b = [math]::Min($Frames - 1, $f + $half); $s = 0.0
  for ($k = $a; $k -le $b; $k++) { $s += $xs[$k] }
  $sm[$f] = $s / ($b - $a + 1)
}

# 4. FilmCraft: Motion x keyframes on the sermon clip (V2 of "Remembering"), y and scale unchanged
$s = $Scale / 100.0; $halfW = 1920 * $s / 2
$p = FcInspect project
$seq = ($p.root.children | Where-Object { $_.name -eq 'Remembering' } | Select-Object -First 1).item
Fx 'sequence.open' @{ item = $seq } | Out-Null
$clip = (FcInspect sequence).video[1].items[0].clip
$cmds = @(); $n = 0
for ($f = 0; $f -lt $Frames; $f += $KeyEvery) {
  $px = $FaceX - ($sm[$f] - 960) * $s
  $px = [math]::Min([math]::Max($px, 1080 - $halfW), $halfW)        # never show the frame edge
  $cmds += KfCmd $clip 'motion' 'position' @([math]::Round($px, 2), $PosY) (F2T $f); $n++
}
$fl = $Frames - 1; $px = [math]::Min([math]::Max($FaceX - ($sm[$fl] - 960) * $s, 1080 - $halfW), $halfW)
$cmds += KfCmd $clip 'motion' 'position' @([math]::Round($px, 2), $PosY) (F2T $fl); $n++
FxBatch $cmds | Out-Null
Fx 'playhead.set' @{ frame = 0 } | Out-Null   # review starts on the first frame
Fx 'file.save' @{} | Out-Null

[ordered]@{
  phase = 'apply'; sermonClip = $clip; trackedFrames = $have; coverage = [math]::Round($have / $Frames, 3)
  faceXRange = @([math]::Round(($sm | Measure-Object -Minimum).Minimum, 1), [math]::Round(($sm | Measure-Object -Maximum).Maximum, 1))
  keyframes = $n; effectcraftProject = $proj
} | ConvertTo-Json
