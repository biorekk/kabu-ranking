# TradingView の公式MCP(読み取り専用の1機能だけ)で、companies.csv の会社のその日の値を見る。
# 結果は raw.jsonl に一時的に置き、make-ranking.ps1 が使ったあとに消す(規約により、ためない)。
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$codes = @(Import-Csv -LiteralPath (Join-Path $here 'companies.csv') -Encoding UTF8 | ForEach-Object { 'TSE:' + $_.'証券コード' })
$cols = '["name","close","change","volume","relative_volume_10d_calc","average_volume_30d_calc","Perf.W","Perf.YTD","Volatility.M","price_52_week_high","price_52_week_low"]'
$calls = @()   # 45社ずつに分けて頼む
for ($i = 0; $i -lt $codes.Count; $i += 45) {
    $part = ConvertTo-Json @($codes[$i..([math]::Min($i + 44, $codes.Count - 1))]) -Compress
    $calls += "Call $($calls.Count + 1): symbols=$part columns=$cols"
}
$prompt = @"
Call the tool mcp__tradingview__mcp-tv-get-symbol-data-batch exactly $($calls.Count) time(s), then reply only: done
Do not retry a failed call. Do not call anything else.
$($calls -join "`n")
"@
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$OutputEncoding = New-Object Text.UTF8Encoding($false)
$out = $prompt | claude -p --model haiku --output-format stream-json --verbose --allowedTools 'mcp__tradingview__mcp-tv-get-symbol-data-batch'
[IO.File]::WriteAllLines((Join-Path $here 'raw.jsonl'), [string[]]$out, (New-Object Text.UTF8Encoding($false)))
"lines: $($out.Count)"