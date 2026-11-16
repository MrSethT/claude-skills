<#
Add WithSubtitles captions to a rendered clip with the WithSubtitles CLI (local app, no MCP).
  -Video    The rendered MP4 (e.g. output\2026\good.mp4).
  -Output   MP4 to write (default: "<video name> withsubtitles.mp4" next to it, the usual naming).
  -Style    Exact style ID (default: the user's starred custom style, currently "Remember";
            else any starred style; else default:modern).
  -Preview  PNG to render at -PreviewTime (default 10 s) for a visual check.
Creates a WithSubtitles project (the app's own speech recognition, word-level timing), sets 9:16
cover framing only when the video is landscape, renders a preview PNG, and exports at 1080 wide
with the source's own frame rate.
Project creation starts the app's engine and can take ~5 minutes; run with a long timeout.
Prints one JSON object: projectId, revision, output, preview, style, groups (caption text).
#>
param(
  [Parameter(Mandatory)][string]$Video,
  [string]$Output,
  [string]$Style,
  [string]$Preview = (Join-Path $env:TEMP 'sermon-clip-ws-preview.png'),
  [double]$PreviewTime = 10
)
$ErrorActionPreference = 'Stop'
$ws = 'C:\Program Files\WithSubtitles\bin\withsubtitles.exe'
if (-not (Test-Path $ws)) { $ws = Join-Path $env:LOCALAPPDATA 'Programs\WithSubtitles\bin\withsubtitles.exe' }
if (-not (Test-Path $ws)) { throw 'WithSubtitles CLI not found.' }
$Video = (Resolve-Path $Video).Path
if (-not $Output) { $Output = [IO.Path]::ChangeExtension($Video, $null).TrimEnd('.') + ' withsubtitles.mp4' }
$dims = (& ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 $Video 2>$null) -split ','
$landscape = ([int]$dims[0] -gt [int]$dims[1])

function Ws([string[]]$argv, [int]$tries = 1) {
  for ($n = 1; ; $n++) {
    # Progress goes to stderr; under 'Stop' Windows PowerShell would turn it into a terminating error.
    $ErrorActionPreference = 'Continue'
    $raw = & $ws @argv --json 2>$null | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    $doc = $null; try { $doc = $raw | ConvertFrom-Json } catch {}
    if ($code -eq 0 -and $doc) { return $doc }
    $msg = if ($doc.data.message) { "$($doc.data.code): $($doc.data.message)" } else { $raw.Trim() }
    if ($n -ge $tries) { throw "withsubtitles $($argv -join ' ') failed: $msg" }
    Start-Sleep -Seconds 5
  }
}

if (-not $Style) {
  $styles = (Ws @('styles')).data.styles
  $pick = $styles | Where-Object { $_.origin -eq 'custom' -and $_.starred } | Select-Object -First 1
  if (-not $pick) { $pick = $styles | Where-Object { $_.starred } | Select-Object -First 1 }
  $Style = if ($pick) { $pick.id } else { 'default:modern' }
}

# The first call after the app has been idle can fail with "Native console transport startup timed out".
$created = Ws @('project', 'create', $Video, '--language', 'en', '--style', $Style) 2
$id = $created.projectId

if ($landscape) {
  $v = Ws @('project', $id, 'video', 'get')
  $v.data = [pscustomobject]@{ aspectRatio = '9:16'; frame = [pscustomobject]@{ fit = 'cover'; offset = [pscustomobject]@{ x = 0.5; y = 0.5 } } }
  $tmp = Join-Path $env:TEMP "ws-video-$id.json"
  $v | ConvertTo-Json -Depth 10 | Out-File $tmp -Encoding utf8
  [void](Ws @('project', $id, 'video', 'update', '--input', $tmp))
}

[void](Ws @('project', $id, 'preview', '--time', "$PreviewTime", '--output', $Preview, '--resolution', '540', '--overwrite'))
$exp = Ws @('project', $id, 'export', '--output', $Output, '--resolution', '1080', '--framerate', 'original', '--audio', '192k', '--overwrite')

$text = Ws @('project', $id, 'transcription', 'get', '--view', 'text')
[ordered]@{
  projectId = $id; revision = $exp.revision; output = $Output; preview = $Preview; style = $Style
  width = $exp.data.width; height = $exp.data.height
  groups = @($text.data.groups | ForEach-Object { $_.text })
} | ConvertTo-Json -Depth 5
