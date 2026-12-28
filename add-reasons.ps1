# いまの ランキング.html に、reasons.csv の「理由」と about.txt などの「会社の説明」を入れ直す。株価は取らない。
#   reasons.csv の見出し: コード,理由,出典,日付(日付は 2026-12-28 の形。記事の日付)
param([string]$Dir = $PSScriptRoot)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
. (Join-Path $PSScriptRoot 'lib.ps1')
try {
    $page = Join-Path $Dir 'ランキング.html'
    if (-not (Test-Path -LiteralPath $page)) { throw 'ランキング.html がありません。先に make-ranking.ps1 を動かしてください。' }
    $x = Add-Extras ([IO.File]::ReadAllText($page, $utf8)) $Dir (Read-Listed $Dir).Names
    Save-Page $page $x.Html
    $x.Log
} catch { "ERROR: $($_.Exception.Message)"; exit 1 }
