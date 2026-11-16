<#
Reduce a PDF below a size limit with PdfCraft (pdfcraft-cli, headless).
  -Path      PDF to reduce. Default: newest *.pdf in Downloads that isn't already a "(reduced)" copy.
  -MaxBytes  Strict upper limit for the result. Default 3,000,000 (3 MB).
  -MinPpi    Image resolution floor (default 200). Images go below it only if nothing at or above
             it gets the file under -MaxBytes.
  -OutPath   Output file. Default: "<name> (reduced).pdf" next to the original, numbered if taken.
Prints one JSON object: input, output, sizes, under_limit, passes.
The original file is never modified.
#>
param(
  [string]$Path,
  [long]$MaxBytes = 3000000,
  [int]$MinPpi = 200,
  [string]$OutPath
)
$ErrorActionPreference = 'Stop'
$cli = 'C:\Program Files\PdfCraft\pdfcraft-cli.exe'
if (-not (Test-Path $cli)) { throw "pdfcraft-cli not found at $cli" }

if (-not $Path) {
  $dl = Join-Path $env:USERPROFILE 'Downloads'
  $latest = Get-ChildItem $dl -Filter *.pdf -File |
    Where-Object { $_.BaseName -notmatch '\(reduced( \d+)?\)$' } |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $latest) { throw "No PDF found in $dl" }
  $Path = $latest.FullName
}
$in = Get-Item -LiteralPath $Path
if ($in.Extension -ne '.pdf') { throw "$($in.FullName) is not a .pdf" }

$result = [ordered]@{
  input = $in.FullName; input_bytes = $in.Length; max_bytes = $MaxBytes
  output = $null; output_bytes = $null; under_limit = $false; passes = @()
}
if ($in.Length -lt $MaxBytes) {
  $result.under_limit = $true; $result.note = 'already under the limit; nothing written'
  $result | ConvertTo-Json -Depth 6; return
}

if (-not $OutPath) {
  $OutPath = Join-Path $in.DirectoryName "$($in.BaseName) (reduced).pdf"; $n = 2
  while (Test-Path -LiteralPath $OutPath) {
    $OutPath = Join-Path $in.DirectoryName "$($in.BaseName) (reduced $n).pdf"; $n++
  }
}
$work = Join-Path ([IO.Path]::GetTempPath()) ("pdf-reduce-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $work | Out-Null
$target = $MaxBytes - 1

# Quality ladder, gentlest first; the run stops at the first copy under the limit.
# Steps at or above -MinPpi always run first. Only if none fits does it go below the floor:
# 150 ppi / JPEG 65, then PdfCraft's target_bytes ladder (110 -> 36 ppi, JPEG 45 -> 12),
# then pass "optimize-aggressive" (strips extras too), then "flatten".
function Image-Settings($ppi, $q) {
  $s = @{ downsample = $true; ppi = $ppi; above_ppi = [int][math]::Round($ppi * 1.25); compression = 'jpeg'; quality = $q }
  @{ preset = 'standard'; color = $s; gray = $s.Clone() }
}
$ladder = @(@{ ppi = 300; q = 85 }, @{ ppi = 250; q = 80 }, @{ ppi = 200; q = 75 }) |
  Where-Object { $_.ppi -gt $MinPpi }
$ladder += @{ ppi = $MinPpi; q = 75 }
$passes = @($ladder | ForEach-Object { @{ name = "ppi-$($_.ppi)-q$($_.q)"; args = (Image-Settings $_.ppi $_.q) } })
if ($MinPpi -gt 150) {
  $passes += @{ name = 'below-floor-ppi-150-q65'; below_floor = $true; args = (Image-Settings 150 65) }
}
$passes += @(
  @{ name = 'optimize-target'; below_floor = $true; args = @{ preset = 'standard'; target_bytes = $target } },
  @{ name = 'optimize-aggressive'; below_floor = $true; args = @{
      preset = 'mobile'; target_bytes = $target; discard_tags = $true; discard_search_index = $true
      discard_print_settings = $true; discard_thumbnails = $true; discard_alternate_images = $true
      discard = @('metadata', 'attachments', 'private-data')
      color = @{ downsample = $true; ppi = 72; above_ppi = 96; compression = 'jpeg'; quality = 30 }
      gray  = @{ downsample = $true; ppi = 72; above_ppi = 96; compression = 'jpeg'; quality = 30 }
      mono  = @{ downsample = $true; ppi = 200; above_ppi = 250; compression = 'jbig2' } } }
)
# Last resort (for vector-heavy pages such as Canva flyers where there are no images to
# shrink): render every page to JPEG at -MinPpi dpi, rebuild the PDF from those images at the same page
# size, OCR it so the text stays searchable, then optimize to the target. Links and real text
# are lost, so it only runs when passes 1-2 can't fit.
$passes += @{ name = 'flatten'; flatten = $true }

function Invoke-Steps($name, $steps) {
  $script = Join-Path $work "$name.json"
  [IO.File]::WriteAllText($script, (ConvertTo-Json -InputObject $steps -Depth 8), (New-Object Text.UTF8Encoding $false))
  $ErrorActionPreference = 'Continue'
  $report = & $cli run --script $script --report 2>&1 | ForEach-Object { "$_" } | Out-String
  $ErrorActionPreference = 'Stop'
  @{ report = $report.Trim(); exit = $LASTEXITCODE }
}

try {
  $best = $null
  $src = $in.FullName; $prefix = ''; $flatNote = $null
  foreach ($p in $passes) {
    if ($p.flatten) {
      # Rebuild the PDF from page images at max(300, MinPpi) dpi, then run the same ladder on it.
      $dpi = [math]::Max(300, $MinPpi)
      $ErrorActionPreference = 'Continue'
      $pages = (& $cli info $in.FullName | Out-String | ConvertFrom-Json).pages
      $imgs = foreach ($i in 1..$pages) {
        $img = Join-Path $work ("page{0:d4}.jpg" -f $i)
        & $cli render $in.FullName --page $i --dpi $dpi --out $img 2>&1 | Out-Null
        $img
      }
      $ErrorActionPreference = 'Stop'
      $flat = Join-Path $work 'flattened.pdf'
      $create = @{ tool = 'doc_create'; args = @{ from = 'images'; paths = @($imgs); dpi = $dpi } }
      $save = @{ tool = 'doc_save'; args = @{ doc = 1; path = $flat } }
      $r = Invoke-Steps 'flatten' @($create, @{ tool = 'ocr_recognize'; args = @{ doc = 1 } }, $save)
      if (-not (Test-Path -LiteralPath $flat)) {
        $r = Invoke-Steps 'flatten-no-ocr' @($create, $save)
        $flatNote = 'OCR failed; the text in this copy is not searchable'
      }
      if (-not (Test-Path -LiteralPath $flat)) {
        $result.passes += [ordered]@{ pass = 'flatten'; bytes = $null; exit = $r.exit; report = $r.report }
        break
      }
      $src = $flat; $prefix = 'flatten+'
      $flatPasses = $passes | Where-Object { $_.name -like 'ppi-*' -or $_.name -like 'below-floor-*' -or $_.name -eq 'optimize-target' }
      $sub = @($flatPasses | ForEach-Object { $_ })
    } else { $sub = @($p) }
    $done = $false
    foreach ($q in $sub) {
      $name = "$prefix$($q.name)"
      $out = Join-Path $work "$($name -replace '\+','_').pdf"
      $a = @{ doc = 1; path = $out } + $q.args
      $r = Invoke-Steps ($name -replace '\+','_') @(@{ tool = 'doc_open'; args = @{ path = $src } }, @{ tool = 'doc_optimize'; args = $a })
      $size = if (Test-Path -LiteralPath $out) { (Get-Item -LiteralPath $out).Length } else { $null }
      $result.passes += [ordered]@{ pass = $name; bytes = $size; exit = $r.exit; note = $(if ($prefix) { $flatNote })
        report = if ($size) { $null } else { $r.report } }
      if ($size -and (-not $best -or $size -lt $best.size)) {
        $best = @{ path = $out; size = $size; pass = $name; below_floor = [bool]$q.below_floor; flattened = [bool]$prefix }
      }
      if ($size -and $size -lt $MaxBytes) { $done = $true; break }
    }
    if ($done) { break }
  }
  if (-not $best) { throw "PdfCraft wrote no output. $($result.passes | ConvertTo-Json -Depth 4)" }
  Copy-Item -LiteralPath $best.path -Destination $OutPath
  $result.output = $OutPath; $result.output_bytes = $best.size
  $result.under_limit = $best.size -lt $MaxBytes
  $result.used_pass = $best.pass
  $result.min_ppi = $MinPpi
  $result.below_min_ppi = $best.below_floor
  $result.flattened = $best.flattened
} finally {
  Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
$result | ConvertTo-Json -Depth 6
