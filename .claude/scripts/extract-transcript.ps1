<#
Condenses a Claude Code session transcript (.jsonl) into a readable digest.

Strips the bulk that makes transcripts unreadable — thinking blocks, full file
contents in tool results, subagent sidechains — while keeping every user prompt
verbatim and a one-line trace of every tool call.

  .\extract-transcript.ps1 -Out digest.txt                  # newest session for this repo
  .\extract-transcript.ps1 -SessionId abc123... -Out d.txt  # a specific session
  .\extract-transcript.ps1 -Out d.txt -ResultChars 800      # keep more tool output
#>
[CmdletBinding()]
param(
    [string]$SessionId,
    [Parameter(Mandatory = $true)][string]$Out,
    [string]$ProjectDir,
    [int]$AssistantChars = 1200,
    [int]$ResultChars = 300,
    [switch]$IncludeSidechains,
    [switch]$UserOnly
)

$ErrorActionPreference = 'Stop'

if (-not $ProjectDir) {
    $slug = (Get-Location).Path -replace ':', '-' -replace '[\\/]', '-'
    $ProjectDir = Join-Path $env:USERPROFILE ".claude\projects\$slug"
}
if (-not (Test-Path $ProjectDir)) { throw "No transcript directory found at $ProjectDir" }

if ($SessionId) {
    $file = Join-Path $ProjectDir "$SessionId.jsonl"
    if (-not (Test-Path $file)) { throw "No transcript for session $SessionId in $ProjectDir" }
} else {
    $newest = Get-ChildItem $ProjectDir -Filter *.jsonl |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $newest) { throw "No .jsonl transcripts in $ProjectDir" }
    $file = $newest.FullName
}

function Squash([string]$s, [int]$max) {
    if ($null -eq $s) { return '' }
    $s = $s -replace '\r?\n', ' ' -replace '\s{2,}', ' '
    $s = $s.Trim()
    if ($s.Length -gt $max) { return $s.Substring(0, $max) + " ...[+$($s.Length - $max) chars]" }
    return $s
}

# Tool calls are logged as one line: the few params that say what was touched.
function ToolLine($block) {
    $i = $block.input
    $bits = @()
    foreach ($k in 'file_path', 'path', 'pattern', 'command', 'url', 'query', 'notebook_path', 'prompt', 'skill', 'subagent_type', 'description') {
        $v = $i.$k
        if ($v) { $bits += "$k=$(Squash ([string]$v) 220)" }
    }
    if ($block.name -eq 'Edit' -and $i.old_string) {
        $bits += "replacing=$(Squash ([string]$i.old_string) 90)"
    }
    if ($block.name -eq 'Write' -and $i.content) {
        $bits += "bytes=$(([string]$i.content).Length)"
    }
    if (-not $bits) { $bits = @('(no notable params)') }
    return "  [tool] $($block.name) $($bits -join '  ')"
}

function ResultText($block) {
    $c = $block.content
    if ($c -is [string]) { return $c }
    if ($c) { return (($c | ForEach-Object { $_.text }) -join ' ') }
    return ''
}

$lines = New-Object System.Collections.Generic.List[string]
$userCount = 0; $asstCount = 0; $toolCount = 0; $sidechain = 0; $errors = 0
$firstTs = $null; $lastTs = $null; $branch = ''; $cwd = ''
$touched = New-Object System.Collections.Generic.HashSet[string]

foreach ($raw in [System.IO.File]::ReadLines($file)) {
    if (-not $raw.Trim()) { continue }
    try { $o = $raw | ConvertFrom-Json } catch { continue }
    if ($o.type -ne 'user' -and $o.type -ne 'assistant') { continue }
    if ($o.isSidechain -and -not $IncludeSidechains) { $sidechain++; continue }

    if ($o.timestamp) { if (-not $firstTs) { $firstTs = $o.timestamp }; $lastTs = $o.timestamp }
    if ($o.gitBranch) { $branch = $o.gitBranch }
    if ($o.cwd) { $cwd = $o.cwd }

    $content = $o.message.content
    if ($content -is [string]) { $content = @([pscustomobject]@{ type = 'text'; text = $content }) }
    if (-not $content) { continue }

    foreach ($b in $content) {
        switch ($b.type) {
            'thinking' { }
            'text' {
                $t = [string]$b.text
                if (-not $t.Trim()) { break }
                if ($o.type -eq 'user') {
                    # System reminders are harness noise, not something the user said.
                    $t = [regex]::Replace($t, '(?s)<system-reminder>.*?</system-reminder>', '')
                    if (-not $t.Trim()) { break }
                    $userCount++
                    $lines.Add('')
                    $lines.Add("=== USER [$($o.timestamp)] ===")
                    $lines.Add($t.Trim())
                } else {
                    $asstCount++
                    if (-not $UserOnly) {
                        $lines.Add("--- assistant ---")
                        $lines.Add((Squash $t $AssistantChars))
                    }
                }
            }
            'tool_use' {
                $toolCount++
                if (-not $UserOnly) { $lines.Add((ToolLine $b)) }
                $fp = $b.input.file_path
                if ($fp -and $b.name -in 'Edit', 'Write', 'NotebookEdit') { [void]$touched.Add([string]$fp) }
            }
            'tool_result' {
                if ($b.is_error) { $errors++ }
                if ($UserOnly) { break }
                $txt = Squash (ResultText $b) $ResultChars
                if ($b.is_error) { $lines.Add("  [tool-ERROR] $txt") }
                elseif ($txt) { $lines.Add("  [result] $txt") }
            }
            'image' { if (-not $UserOnly) { $lines.Add('  [image omitted]') } }
        }
    }
}

$header = @(
    "TRANSCRIPT DIGEST"
    "source      : $file"
    "cwd         : $cwd"
    "git branch  : $branch"
    "span        : $firstTs  ->  $lastTs"
    "counts      : $userCount user turns, $asstCount assistant texts, $toolCount tool calls, $errors tool errors, $sidechain sidechain entries skipped"
    "files written/edited during session:"
)
if ($touched.Count) { $header += ($touched | Sort-Object | ForEach-Object { "  - $_" }) }
else { $header += "  (none)" }
$header += "=" * 70

$outDir = Split-Path -Parent $Out
if ($outDir -and -not (Test-Path $outDir)) { New-Item -ItemType Directory -Force $outDir | Out-Null }
($header + $lines) | Out-File -FilePath $Out -Encoding utf8

$size = (Get-Item $Out).Length
Write-Output "Wrote $Out ($([math]::Round($size / 1KB, 1)) KB) from $(Split-Path -Leaf $file) ($([math]::Round((Get-Item $file).Length / 1KB, 1)) KB raw)"
