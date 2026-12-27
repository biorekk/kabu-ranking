# TradingView の公式MCPのスクリーナー(読み取り専用)で、東証全体の
# 値上がり上位100・値下がり上位100・出来高急増(最大200)だけを見る。全社の株価は取らない。
# 結果は raw-market.jsonl に一時的に置き、make-ranking.ps1 が使ったあとに消す。
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$tool = 'mcp__tradingview__mcp-tv-run-screener'
$cols = '["name","close","change","volume","relative_volume_10d_calc","Volatility.M"]'
$base = '"exchange":["TSE"],"type":"stock","is_primary":true'
$prompt = @"
Call the tool $tool exactly three times with exactly these arguments, then reply only: done
Do not retry a failed call. Do not call any other tradingview tool. Never change the arguments.
Call 1: {"market":"japan","filters":{$base,"volume":[1,null]},"sort_by":"change","sort_order":"desc","limit":100,"columns":$cols}
Call 2: {"market":"japan","filters":{$base,"volume":[1,null]},"sort_by":"change","sort_order":"asc","limit":100,"columns":$cols}
Call 3: {"market":"japan","filters":{$base,"relative_volume_10d_calc":[3,null],"Value.Traded":[10000000,null]},"sort_by":"relative_volume_10d_calc","sort_order":"desc","limit":200,"columns":$cols}
"@
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$OutputEncoding = New-Object Text.UTF8Encoding($false)
$out = $prompt | claude -p --model haiku --output-format stream-json --verbose --allowedTools $tool
[IO.File]::WriteAllLines((Join-Path $here 'raw-market.jsonl'), [string[]]$out, (New-Object Text.UTF8Encoding($false)))
"lines: $($out.Count)"
