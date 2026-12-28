# e2e.ps1 が使う、にせものの claude。頼まれた内容を読み、架空の値を返す。KABU_FAKE で失敗のしかたを変える。
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
[Console]::OutputEncoding = $utf8
$text = (New-Object IO.StreamReader([Console]::OpenStandardInput(), $utf8)).ReadToEnd()
$mode = $env:KABU_FAKE
$tool = [regex]::Match($text, 'mcp__tradingview__[a-z-]+').Value
$calls = @([regex]::Matches($text, '(?m)^Call \d+: (.+)$') | ForEach-Object { $_.Groups[1].Value.Trim() | ConvertFrom-Json })
$part = if ($tool -like '*screener') { 'market' } else { 'quotes' }
if ($mode -eq 'exit1') { exit 1 }
if ($mode -eq 'broken') { '{"type":"assistant","mess'; exit 0 }
if ($mode -eq 'market-fail' -and $part -eq 'market') { exit 1 }
$lines = @(& $env:KABU_SAMPLE $part $calls $tool)
if ($mode -eq 'cut') { $lines = $lines[0..1] }
if ($mode -eq 'extra') { $lines = @($lines[0].Replace($tool, 'mcp__tradingview__other')) + $lines[1..9] }
if ($mode -eq 'partial' -and $part -eq 'quotes') { $lines[1] = $lines[1].Replace('TSE:A003', 'TSE:X003').Replace('\"close\":540', '\"close\":null') }
if ($mode -eq 'most-missing' -and $part -eq 'quotes') { foreach ($c in 'A001', 'A002', 'A003', 'A004') { $lines[1] = $lines[1].Replace("TSE:$c", "TSE:X$($c.Substring(1))") } }
$lines
exit 0
