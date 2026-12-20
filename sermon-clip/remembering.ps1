<#
Load a sermon section into the "Remembering What We've Heard" FilmCraft project and rebuild the
parts of the "Remembering" sequence that depend on the section's length (recreated from
Remembering_16x9_V3.kdenlive; the Intro nested sequence and the opening sun shot never change).
  -Video           Section file from get-section.ps1.
  -SourceInFrames  Where the section starts inside -Video (get-section's sourceInFrames).
  -AudioFrames     Section length in frames (get-section's audioFrames). The sermon picture runs
                   30 frames longer and fades out over its last 24 frames; the outro starts there.
  -Project         Default: G:\My Drive\GSBC\Videos\Remembering What\Remembering_16x9_V4.fcproj
  -Position/-Scale Sermon reframe (default 494,960 @ 178%: the pulpit crop, just tall enough to fill
                   1920; the old Kdenlive 176.04% left 9 px gaps). Side camera: 494,970 @ 180.
Needs FilmCraft running with its bridge (the /filmcraft skill). Saves the project.
Prints JSON: sequence, sermonVideo/sermonAudio clip ids, durationFrames, durationSeconds.
#>
param(
  [Parameter(Mandatory)][string]$Video,
  [Parameter(Mandatory)][int]$SourceInFrames,
  [Parameter(Mandatory)][int]$AudioFrames,
  [string]$Project = 'G:\My Drive\GSBC\Videos\Remembering What\Remembering_16x9_V4.fcproj',
  [double[]]$Position = @(494, 960),
  [double]$Scale = 178
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\fc-lib.ps1"
$Video = (Resolve-Path -LiteralPath $Video).Path
$LA = $AudioFrames; $LV = $LA + 30; $END = $LV + 102
if ($LV -lt 140) { throw "Section too short ($LA frames); the intro alone is 128 frames." }

# Project open?
$proj = FcInspect project
if ($proj.path -ne $Project) { Fx 'file.open' @{ path = $Project } | Out-Null; $proj = FcInspect project }
function Item([string]$pattern) { ($proj.root.children | Where-Object { $_.name -like $pattern } | Select-Object -First 1).item }
$seq = Item 'Remembering'; $sun = Item 'sun shot of church.mp4'; $still = Item 'sun shot still.jpg'
$green = Item 'green block.png'; $white = Item 'white block.png'; $hymn = Item 'Take My Life*'
foreach ($n in 'seq', 'sun', 'still', 'green', 'white', 'hymn') { if (-not (Get-Variable $n -ValueOnly)) { throw "Project item for '$n' not found." } }

$imp = Fx 'file.import' @{ paths = @($Video) }
$sec = $imp.items[0]
if (-not $sec) { $proj = FcInspect project; $sec = ($proj.root.children | Where-Object { $_.name -eq (Split-Path $Video -Leaf) } | Select-Object -Last 1).item }

Fx 'sequence.open' @{ item = $seq } | Out-Null
$s = FcInspect sequence
$V = @($s.video | ForEach-Object { $_.id }); $A = @($s.audio | ForEach-Object { $_.id })
if ($V.Count -lt 5 -or $A.Count -lt 2) { throw 'Remembering sequence does not have 5 video + 2 audio tracks.' }
$del = @()
$del += @($s.video[0].items | Where-Object { $_.startFrame -ge 128 } | ForEach-Object { $_.clip })   # outro sun shot + still
$del += @($s.video[1].items | ForEach-Object { $_.clip })                                          # sermon picture
$del += @($s.video[2].items | Where-Object { $_.startFrame -ge 128 } | ForEach-Object { $_.clip })   # outro green bar
$del += @($s.video[3].items | ForEach-Object { $_.clip }) + @($s.video[4].items | ForEach-Object { $_.clip })
$del += @($s.audio[0].items | ForEach-Object { $_.clip }) + @($s.audio[1].items | ForEach-Object { $_.clip })
$del = @($del | Where-Object { $_ })
if ($del.Count) { Fx 'timeline.delete' @{ clips = $del } | Out-Null }

function Place($item, $track, [int]$frame, [int]$len, $srcFrame, [bool]$video = $true, [bool]$audio = $false) {
  $p = @{ item = $item; track = $track; frame = $frame; duration = @{ frame = $len }; insert = $false; video = $video; audio = $audio }
  if ($null -ne $srcFrame) { $p.sourceIn = (F2T $srcFrame) }
  (Fx 'timeline.place' $p).clips[0]
}
function MotionCmds($clip, $pos, $scale) {
  @(@{ id = 'effects.setParam'; params = @{ clip = $clip; effect = 'motion'; param = 'position'; value = $pos } },
    @{ id = 'effects.setParam'; params = @{ clip = $clip; effect = 'motion'; param = 'scale'; value = $scale } })
}
function AmpDb([double]$a) { if ($a -le 0) { return -96.0 }; [math]::Max(-96.0, 20 * [math]::Log10($a)) }

# Sermon picture (V2) and sound (A2)
$sv = Place $sec $V[1] 0 $LV $SourceInFrames $true $false
$sa = Place $sec $A[1] 0 $LA $SourceInFrames $false $true
$cmds = @()
$cmds += MotionCmds $sv $Position $Scale
$cmds += KfCmd $sv 1 'opacity' 100 (F2T ($LV - 24))
$cmds += KfCmd $sv 1 'opacity' 0 (F2T ($LV - 1))
# Sermon voice fades in over the first $VoiceFadeIn frames (added 2026-11-22: the hard start was abrupt)
$VoiceFadeIn = 15
foreach ($f in 0..$VoiceFadeIn) { $cmds += KfCmd $sa 0 'level' (AmpDb ($f / [double]$VoiceFadeIn)) (F2T $f) }
foreach ($f in ($LA - 24)..($LA - 1)) { $cmds += KfCmd $sa 0 'level' (AmpDb (($LA - 1 - $f) / 23.0)) (F2T $f) }

# Outro sun shot + still (V1), green bar (V3), white rule (V4)
$sb = Place $sun $V[0] ($LV - 24) 108 474
$st = Place $still $V[0] ($LV + 84) 18 $null
$cmds += MotionCmds $sb @(613, 1075) 202.5
$cmds += MotionCmds $st @(613, 1075) 202.5
$gb = Place $green $V[2] $LV 102 $null
$wr = Place $white $V[3] $LV 102 $null
FxBatch $cmds | Out-Null
FxBatch (RectCmds $gb '00:00:00.000=155 146 1 1 1.000000;00:00:00.501=156 146 857 137 1.000000' $LV 102 1920 1080 1) | Out-Null
FxBatch (RectCmds $wr '00:00:00.000q=-48 146 1 4 1.000000;00:00:00.267q=-48 146 1064 5 1.000000' $LV 102 1920 1080 1) | Out-Null

# Website title (V5)
$u = (Fx 'graphics.newText' @{ text = 'ganttstreetbaptist.org'; position = @(0, 129); box = @(1001, 188); size = 86; font = 'Tahoma'; fontStyle = 'Bold'; seconds = (102 * 1001 / 30000); track = 4; time = (F2T $LV) }).clip
Fx 'graphics.setText' @{ clip = $u; layer = 0; text = 'ganttstreetbaptist.org' } | Out-Null
Fx 'graphics.set' @{ clip = $u; layer = 0; props = @{ align = 'right'; leading = -36; shadow = $true; shadow_color = '#000000'; shadow_opacity = (100 * 100 / 255); shadow_angle = 135; shadow_distance = [math]::Sqrt(18); shadow_blur = 0; shadow_size = 0 } } | Out-Null
Fx 'effects.apply' @{ clips = @($u); effect = 'crop' } | Out-Null
FxBatch @(@{ id = 'effects.setParam'; params = @{ clip = $u; effect = 4; param = 'right'; value = (100 * 0.0546296) } },
  (KfCmd $u 1 'opacity' 0 (F2T $LV)), (KfCmd $u 1 'opacity' 100 (F2T ($LV + 6)))) | Out-Null

# Hymn bed (A1): fade in over 30 frames, duck to about -17 dB under the sermon, back up for the outro
$hy = Place $hymn $A[0] 0 $END 29 $false $true
$duck = ParseAnim "0=0;29=0;57=-17.2341;$($LV - 50)=-18.7722;$($LV + 38)=-0.127389"
$cmds = @()
foreach ($f in 0..30) { $cmds += KfCmd $hy 0 'level' ([math]::Max(-96, (EvalAnim $duck $f)[0] + (AmpDb ($f / 30.0)))) (F2T $f) }
foreach ($f in 57, ($LV - 50), ($LV + 38)) { $cmds += KfCmd $hy 0 'level' (EvalAnim $duck $f)[0] (F2T $f) }
FxBatch $cmds | Out-Null

Fx 'playhead.set' @{ frame = 0 } | Out-Null   # review starts on the first frame
Fx 'file.save' @{} | Out-Null
[ordered]@{
  project = $Project; sequence = $seq; sectionItem = $sec; sermonVideo = $sv; sermonAudio = $sa
  durationFrames = $END; durationSeconds = [math]::Round($END * 1001 / 30000, 3)
} | ConvertTo-Json
