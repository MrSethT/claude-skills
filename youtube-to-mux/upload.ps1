<#
PUT a local file to a Mux direct-upload URL (from mux.video.uploads.create).
  -File  The video file.   -Url  The upload's `url`.
Prints one JSON object: ok, http_status, bytes, seconds.
#>
param(
  [Parameter(Mandatory)][string]$File,
  [Parameter(Mandatory)][string]$Url
)
$ErrorActionPreference = 'Stop'
$f = Get-Item -LiteralPath $File
$sw = [Diagnostics.Stopwatch]::StartNew()
$ErrorActionPreference = 'Continue'
# curl.exe streams the file (no loading it into memory) and retries transient failures.
$status = & curl.exe --silent --show-error --retry 3 --retry-all-errors --globoff -X PUT `
  -H 'Content-Type: application/octet-stream' --upload-file $f.FullName `
  -o NUL -w '%{http_code}' $Url 2>&1
$code = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
$http = "$status" -replace '\D', ''
[ordered]@{
  ok = ($code -eq 0 -and $http -match '^2'); http_status = $http; curl_exit = $code
  bytes = $f.Length; seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1)
} | ConvertTo-Json
