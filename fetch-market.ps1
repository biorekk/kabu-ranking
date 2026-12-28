# TradingView の公式MCPのスクリーナー(読み取り専用)で、東証全体の
# 値上がり上位100・値下がり上位100・出来高急増(最大200)だけを1回ずつ見る。全社の株価は取らない。
# 結果はファイルに書かず、呼んだプログラムにそのまま渡す。
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib.ps1')
Invoke-TradingView $TOOL_MARKET @(Get-MarketCalls)
