<#
Download a YouTube video at its best quality with yt-dlp (best video + best audio, merged by ffmpeg).
  -Url     YouTube URL (required). A Google Drive video link works too: it takes the original file.
  -OutDir  Folder for the file. Default: %USERPROFILE%\Downloads\YouTube.
Prints one JSON object: file, bytes, title, id, width, height, fps, vcodec, acodec, duration.
#>
param(
  [Parameter(Mandatory)][string]$Url,
  [string]$OutDir = (Join-Path $env:USERPROFILE 'Downloads\YouTube')
)
$ErrorActionPreference = 'Stop'

# A shell started before a winget install has a stale PATH: reload it, then fall back to the
# winget package folders.
$env:Path = @([Environment]::GetEnvironmentVariable('Path', 'Machine'), [Environment]::GetEnvironmentVariable('Path', 'User'),
  (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links'), $env:Path) -join ';'
foreach ($tool in 'yt-dlp', 'ffmpeg') {
  if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
    $pkgs = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    $exe = Get-ChildItem $pkgs -Recurse -Filter "$tool.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($exe) { $env:Path = "$($exe.DirectoryName);$env:Path" }
  }
  if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
    throw "$tool is not installed. Install it with: winget install -e --id $(if ($tool -eq 'yt-dlp') { 'yt-dlp.yt-dlp' } else { 'Gyan.FFmpeg' })"
  }
}
New-Item -ItemType Directory -Force $OutDir | Out-Null

# Best video + best audio, highest resolution/fps/bitrate first. MKV holds any codec pair
# (VP9/AV1 + Opus included) without re-encoding; Mux accepts MKV.
# HLS (m3u8) video is a last resort: YouTube lists it with a higher estimated bitrate, so it
# wins the sort, but it can arrive truncated with untimed packets that ffmpeg refuses to merge.
$drive = $Url -match '^https://drive\.google\.com/'
$format = if ($drive) { 'source/bv*+ba/b' } else { 'bv*[protocol!*=m3u8]+ba/bv*+ba/b' }
$ytArgs = @(
  '-f', $format, '-S', 'res,fps,hdr:12,vbr,abr',
  '--merge-output-format', 'mkv', '--no-playlist', '--no-progress', '--no-overwrites',
  '-o', (Join-Path $OutDir '%(title).150B [%(id)s].%(ext)s'),
  '--print', 'after_move:%(.{filepath,title,id,width,height,fps,vcodec,acodec,duration})j',
  $Url
)
$ErrorActionPreference = 'Continue'
$out = & yt-dlp @ytArgs 2>&1 | ForEach-Object { "$_" }
$code = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
$json = $out | Where-Object { $_ -like '{*' } | Select-Object -Last 1
if ($code -ne 0 -or -not $json) { throw "yt-dlp failed (exit $code):`n$($out -join "`n")" }
$info = $json | ConvertFrom-Json
$file = Get-Item -LiteralPath $info.filepath
if ($drive) {
  # Drive does not say what is in the original file, and its title is the file name.
  $probe = & ffprobe -v error -show_streams -show_format -of json $file.FullName | Out-String | ConvertFrom-Json
  $v = $probe.streams | Where-Object codec_type -eq 'video' | Select-Object -First 1
  if (-not $v) { throw 'That Google Drive file is not a video.' }
  $a = $probe.streams | Where-Object codec_type -eq 'audio' | Select-Object -First 1
  $rate = $v.avg_frame_rate -split '/'
  $info = [pscustomobject]@{
    title = $info.title -replace '\.(mp4|mov|m4v|mkv|avi|webm|wmv|mpg|mpeg|3gp)$', ''; id = $info.id
    width = $v.width; height = $v.height
    fps = $(if ([double]$rate[1]) { [math]::Round([double]$rate[0] / [double]$rate[1], 2) })
    vcodec = $v.codec_name; acodec = $a.codec_name; duration = [math]::Round([double]$probe.format.duration, 2)
  }
}
[ordered]@{
  file = $file.FullName; bytes = $file.Length; title = $info.title; id = $info.id
  width = $info.width; height = $info.height; fps = $info.fps
  vcodec = $info.vcodec; acodec = $info.acodec; duration = $info.duration
} | ConvertTo-Json
