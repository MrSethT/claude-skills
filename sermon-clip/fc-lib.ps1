# FilmCraft bridge helpers + Kdenlive/MLT keyframe evaluation, shared by the sermon-clip scripts.
# Dot-source it: . "$PSScriptRoot\fc-lib.ps1"

$script:FcExe = 'C:\Program Files\ArtCraft\FilmCraft\filmcraft-cli.exe'
$env:FILMCRAFT_CONTROL_TOKEN = (Get-Content "$env:APPDATA\FilmCraft\control.token" -Raw).Trim()
$script:TPS = [int64]254016000000          # ticks per second
$script:TPF = [int64]8475667200            # ticks per frame at 30000/1001
function F2T([double]$frame) { [int64][math]::Round($frame * $script:TPF) }
function Fx([string]$id, $params = @{}) {
  $json = ($params | ConvertTo-Json -Depth 20 -Compress)
  $tmp = [IO.Path]::GetTempFileName()
  [IO.File]::WriteAllText($tmp, "{`"id`":`"$id`",`"params`":$json}`n", (New-Object Text.UTF8Encoding $false))
  $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $out = & $script:FcExe --bridge 127.0.0.1:9878 --compact run $tmp 2>&1 | Out-String
  $code = $LASTEXITCODE; $ErrorActionPreference = $old
  Remove-Item $tmp -ErrorAction SilentlyContinue
  if ($code -ne 0) { throw "FilmCraft $id failed ($code): $out`nparams: $json" }
  $line = ($out -split "`r?`n" | Where-Object { $_.Trim().StartsWith('{') -or $_.Trim().StartsWith('[') } | Select-Object -Last 1)
  if ($line) {
    $doc = $null; try { $doc = $line | ConvertFrom-Json } catch { return $out }
    if ($doc.PSObject.Properties.Name -contains 'ok') {
      if (-not $doc.ok) { throw "FilmCraft $id not ok: $line`nparams: $json" }
      return $doc.result
    }
    return $doc
  }
  $out
}
function FcInspect([string]$what = 'sequence') {
  $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $o = & $script:FcExe --bridge 127.0.0.1:9878 --compact inspect $what 2>&1 | Out-String
  $ErrorActionPreference = $old
  $o | ConvertFrom-Json
}

$script:FPS = 30000.0 / 1001.0

function TcToFrame([string]$tc) {
  # Kdenlive writes hh:mm:ss.mmm from frames; under a minute this rounds back exactly.
  $p = $tc.Split(':'); $sec = [double]$p[0] * 3600 + [double]$p[1] * 60 + [double]::Parse($p[2], [Globalization.CultureInfo]::InvariantCulture)
  [int][math]::Round($sec * $script:FPS)
}

function ParseAnim([string]$s) {
  # "00:00:00.467q=155 146 858 126 1.0;..." -> list of @{ f; type; v=[double[]] }
  $keys = @()
  foreach ($part in $s.Split(';')) {
    if (-not $part) { continue }
    $eq = $part.IndexOf('='); $t = $part.Substring(0, $eq); $val = $part.Substring($eq + 1)
    $type = ''
    if ($t -match '([^\d.:])$') { $type = $Matches[1]; $t = $t.Substring(0, $t.Length - 1) }
    $f = if ($t -match ':') { TcToFrame $t } else { [int]$t }
    $v = @($val.Trim().Split(' ') | Where-Object { $_ -ne '' } | ForEach-Object { [double]::Parse($_, [Globalization.CultureInfo]::InvariantCulture) })
    $keys += , @{ f = $f; type = $type; v = $v }
  }
  , $keys
}

function Ease([string]$type, [double]$t) {
  switch -CaseSensitive ($type) {
    ''  { return $t }
    'q' { if ($t -ge 1) { return 1.0 }; return 1.0 - [math]::Pow(2.0, -10.0 * $t) }   # exponential out
    '$' { return $t * $t * (3 - 2 * $t) }                                             # smooth natural (flat neighbours)
    '|' { return 0.0 }
    default { throw "Unsupported MLT keyframe type '$type'" }
  }
}

function EvalAnim($keys, [int]$frame) {
  if ($frame -le $keys[0].f) { return $keys[0].v }
  for ($i = 0; $i -lt $keys.Count - 1; $i++) {
    $a = $keys[$i]; $b = $keys[$i + 1]
    if ($frame -le $b.f) {
      $t = Ease $a.type (($frame - $a.f) / [double]($b.f - $a.f))
      $out = @(); for ($k = 0; $k -lt $a.v.Count; $k++) { $out += $a.v[$k] + ($b.v[$k] - $a.v[$k]) * $t }
      return $out
    }
  }
  $keys[$keys.Count - 1].v
}

function KeyFrames($keys, [int]$len) {
  # Frames needing a FilmCraft keyframe so that linear interpolation reproduces the MLT curve exactly:
  # every MLT key, plus every frame inside a non-linear segment.
  $set = New-Object 'System.Collections.Generic.SortedSet[int]'
  for ($i = 0; $i -lt $keys.Count; $i++) {
    $f = [math]::Min([math]::Max($keys[$i].f, 0), $len - 1); [void]$set.Add($f)
    if ($i -lt $keys.Count - 1 -and $keys[$i].type -ne '' -and $keys[$i + 1].f -gt $keys[$i].f) {
      for ($g = $keys[$i].f; $g -le $keys[$i + 1].f; $g++) { if ($g -ge 0 -and $g -lt $len) { [void]$set.Add($g) } }
    }
  }
  , @($set)
}

function FxBatch($cmds) {
  # $cmds: array of @{ id=..; params=@{..} }; runs them in one `run` call; returns results in order.
  if (-not $cmds -or $cmds.Count -eq 0) { return @() }
  $tmp = [IO.Path]::GetTempFileName()
  $sb = New-Object Text.StringBuilder
  foreach ($c in $cmds) { [void]$sb.AppendLine((@{ id = $c.id; params = $c.params } | ConvertTo-Json -Depth 20 -Compress)) }
  [IO.File]::WriteAllText($tmp, $sb.ToString(), (New-Object Text.UTF8Encoding $false))
  $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $out = & $script:FcExe --bridge 127.0.0.1:9878 --compact run $tmp 2>&1 | Out-String
  $code = $LASTEXITCODE; $ErrorActionPreference = $old
  Remove-Item $tmp -ErrorAction SilentlyContinue
  $docs = @($out -split "`r?`n" | Where-Object { $_.Trim().StartsWith('{') } | ForEach-Object { $_ | ConvertFrom-Json })
  $bad = @($docs | Where-Object { $_.PSObject.Properties.Name -contains 'ok' -and -not $_.ok })
  if ($code -ne 0 -or $bad.Count) { throw "FilmCraft batch failed ($code): $(($bad | ConvertTo-Json -Depth 6 -Compress))`n$out" }
  , @($docs | ForEach-Object { $_.result })
}

function KfCmd([int]$clip, $effect, [string]$param, $value, [int64]$time) {
  @{ id = 'effects.setParam'; params = @{ clip = $clip; effect = $effect; param = $param; value = $value; time = $time; keyframe = $true } }
}

# Motion/opacity keyframe commands for a qtblend rect animation on a clip.
#   $start: clip start frame on its timeline; $len: clip length in frames
#   $srcW/$srcH: FilmCraft native size of the clip's media
#   $distort: 1 = stretch to rect; 0 = fit inside rect keeping the *Kdenlive* source aspect ($kdW x $kdH)
function RectCmds([int]$clip, [string]$anim, [int]$start, [int]$len, [double]$srcW, [double]$srcH, [int]$distort, [double]$kdW = 0, [double]$kdH = 0) {
  $keys = ParseAnim $anim
  $frames = KeyFrames $keys $len
  $cmds = @()
  $cmds += @{ id = 'effects.setParam'; params = @{ clip = $clip; effect = 'motion'; param = 'uniform_scale'; value = $false } }
  foreach ($f in $frames) {
    $v = EvalAnim $keys $f
    $x = $v[0]; $y = $v[1]; $w = $v[2]; $h = $v[3]; $o = if ($v.Count -ge 5) { $v[4] } else { 1.0 }
    if ($distort) { $dw = $w; $dh = $h }
    else { $s = [math]::Min($w / $kdW, $h / $kdH); $dw = $kdW * $s; $dh = $kdH * $s }
    $cx = $x + $w / 2; $cy = $y + $h / 2
    $t = F2T ($start + $f)
    $cmds += KfCmd $clip 'motion' 'position' @($cx, $cy) $t
    $cmds += KfCmd $clip 'motion' 'scale_width' (100.0 * $dw / $srcW) $t
    $cmds += KfCmd $clip 'motion' 'scale' (100.0 * $dh / $srcH) $t
    $cmds += KfCmd $clip 1 'opacity' (100.0 * $o) $t      # effect 1 = Opacity
  }
  , $cmds
}
