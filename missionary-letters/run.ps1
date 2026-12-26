<#
Runs the missionary-letters skill unattended. Started by the Windows scheduled task "Missionary letters".
  -DryRun  Look only: the tools that change the site, Mux or the mailbox are not allowed.
Keeps a log per run in %LOCALAPPDATA%\missionary-letters\logs and shows a Windows notification unless there was nothing new.
#>
param([switch]$DryRun)
$ErrorActionPreference = 'Stop'
$work = Join-Path $env:LOCALAPPDATA 'missionary-letters'
$logs = Join-Path $work 'logs'
New-Item -ItemType Directory -Force $logs | Out-Null
$log = Join-Path $logs ((Get-Date -Format 'yyyy-MM-dd HHmm') + $(if ($DryRun) { ' dry run' }) + '.txt')

$helper = 'python C:/Users/mrset/.claude/skills/missionary-letters/letters.py'
$allowed = @(
  'Skill(missionary-letters)', 'ToolSearch',
  "Bash($helper pdf *)", "Bash($helper scan *)", "Bash($helper split *)", "Bash($helper seen list)",
  'Read(//c/Users/mrset/AppData/Local/missionary-letters/**)', 'Read(//c/Users/mrset/.claude/skills/youtube-to-mux/SKILL.md)',
  'mcp__claude_ai_Microsoft_365__outlook_email_search', 'mcp__claude_ai_Microsoft_365__read_resource',
  'mcp__gsbc__search_missionaries', 'mcp__gsbc__search_missionary_letters'
)
if (-not $DryRun) {
  $allowed += "Bash($helper upload *)", "Bash($helper video *)", "Bash($helper send-video *)", "Bash($helper seen add *)",
    'mcp__claude_ai_Microsoft_365__outlook_modify_labels', 'mcp__gsbc__create_letter_upload', 'mcp__gsbc__add_missionary_letter',
    'mcp__mux__execute'
}
$prompt = '/missionary-letters' + $(if ($DryRun) { ' dry run' })

Set-Location $work
$env:BASH_DEFAULT_TIMEOUT_MS = '600000'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
# dontAsk refuses every tool that is not in the list above instead of waiting for an answer.
$ErrorActionPreference = 'Continue'
$out = $null | & "$env:USERPROFILE\.local\bin\claude.exe" -p $prompt --model sonnet --permission-mode dontAsk `
  --tools 'Bash,Read,Skill,ToolSearch' --allowedTools ($allowed -join ',') 2>&1 | ForEach-Object { "$_" }
$code = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
$out + "exit code $code" | Out-File $log -Encoding utf8

# Downloaded letters are on the site by now, and old logs are of no use.
Get-ChildItem (Join-Path $work 'files') -Directory -ErrorAction SilentlyContinue |
  Where-Object LastWriteTime -lt (Get-Date).AddDays(-14) | Remove-Item -Recurse -Force
Get-ChildItem $logs -Filter *.txt | Where-Object LastWriteTime -lt (Get-Date).AddDays(-60) | Remove-Item -Force

$last = $out | Where-Object { $_ -match '^\W*(RESULT|ATTENTION):' } | Select-Object -Last 1
if ($code -ne 0 -or -not $last) { $last = 'ATTENTION: the run did not finish' }
if ($last -match 'RESULT: nothing new') { return }

$null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
$xml = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)
$text = $xml.GetElementsByTagName('text')
$null = $text.Item(0).AppendChild($xml.CreateTextNode('Missionary letters'))
$null = $text.Item(1).AppendChild($xml.CreateTextNode((($last -replace '^\W*(RESULT|ATTENTION):\s*', '') -replace '\*', '') + '. Click to see the report.'))
$xml.DocumentElement.SetAttribute('activationType', 'protocol')
$xml.DocumentElement.SetAttribute('launch', ([Uri]$log).AbsoluteUri)
$app = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($app).Show([Windows.UI.Notifications.ToastNotification]::new($xml))
