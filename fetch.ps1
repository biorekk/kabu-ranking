# TradingView の公式MCP(読み取り専用の1機能だけ)で、登録した会社の値を1回だけ見る。
# 結果はファイルに書かず、呼んだプログラムにそのまま渡す。
param([Parameter(Mandatory)][string[]]$Codes)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib.ps1')
Invoke-TradingView $TOOL_QUOTES @(Get-QuoteCalls $Codes)
