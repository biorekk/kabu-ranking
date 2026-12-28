# 全体の確認。にせものの claude と架空の値だけを使い、成功・失敗したときの画面とファイルを確かめる。
# 通信も、本物の Claude も TradingView も使わない。最後に NG: 0 と出れば合格。
#   使い方: powershell -ExecutionPolicy RemoteSigned -File tests\e2e.ps1
param([switch]$Keep)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$src = Split-Path $PSScriptRoot; $utf8 = New-Object Text.UTF8Encoding($false); $script:ng = 0
$dir = Join-Path ([IO.Path]::GetTempPath()) ('kabu-e2e-' + [guid]::NewGuid().ToString('N')); $null = New-Item -ItemType Directory $dir
function Assert-True($name, $ok) { if (-not $ok) { $script:ng++ }; '{0} {1}' -f $(if ($ok) { 'OK' } else { 'NG' }), $name }
function Invoke-Run($mode, $arg = '-RealData') { $env:KABU_FAKE = $mode; $script:log = (& powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File (Join-Path $dir 'make-ranking.ps1') $arg) -join "`n"; $script:code = $LASTEXITCODE; $script:html = if (Test-Path -LiteralPath $page) { [IO.File]::ReadAllText($page, $utf8) } else { '' } }
function Test-NoLeft { -not @(Get-ChildItem -LiteralPath $dir -Recurse | Where-Object { $_.Name -match '\.jsonl$|\.tmp$|last-mark' }).Count }
$path = $env:PATH
try {
    Copy-Item (Join-Path $src '*.ps1') $dir
    foreach ($f in 'companies.csv', '東証上場会社一覧.csv', 'about.txt') { Copy-Item -LiteralPath (Join-Path $src "sample\$f") $dir }
    $bin = Join-Path $dir 'bin'; $null = New-Item -ItemType Directory $bin
    [IO.File]::WriteAllText((Join-Path $bin 'claude.cmd'), "@powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File `"%KABU_BIN%`"`r`n", [Text.Encoding]::ASCII)
    $env:KABU_BIN = Join-Path $PSScriptRoot 'fake-claude.ps1'; $env:KABU_SAMPLE = Join-Path $src 'sample\make-sample.ps1'; $env:PATH = "$bin;$path"
    $page = Join-Path $dir 'ランキング.html'

    Invoke-Run '' '-Detail'
    Assert-True '-RealData なしでは取りに行かない' ($code -eq 2 -and -not $html)

    [IO.File]::WriteAllText((Join-Path $dir 'raw.jsonl'), 'old', $utf8)
    [IO.File]::WriteAllText((Join-Path $dir 'reasons.csv'), "コード,理由,出典,日付`nA001,</script><img src=x onerror=window.HACK=1>,https://example.com/a,2026-12-28`n", $utf8)
    Invoke-Run 'ok'
    Assert-True '正しく作れる' ($code -eq 0 -and $html.Contains('8社のうち8社') -and $html.Contains('</html>'))
    Assert-True '一時ファイルが残らない(前の版の残りも消える)' (Test-NoLeft)
    Assert-True '株価をコンソールに出さない' (-not $log.Contains('1,240円'))
    Assert-True '理由の中のタグが、そのまま入らない' (-not $html.Contains('<img src=x'))
    Assert-True '出来高0は「取引なし」' $html.Contains('>取引なし</td>')
    $good = $html

    foreach ($m in 'exit1', 'broken', 'cut', 'extra', 'most-missing') {
        [IO.File]::WriteAllText($page, $good, $utf8); Invoke-Run $m
        Assert-True "失敗($m): エラーで終わる" ($code -eq 1 -and $log.Contains('ERROR:'))
        Assert-True "失敗($m): 前の画面に「古い」と出る" ($html.Contains('の更新に失敗しました') -and $html.Contains('1,240円'))
        Assert-True "失敗($m): 一時ファイルが残らない" (Test-NoLeft)
    }
    Invoke-Run 'ok'
    Assert-True '次に成功すると「古い」が消える' ($code -eq 0 -and -not $html.Contains('の更新に失敗しました'))

    Invoke-Run 'partial'
    Assert-True '一部だけ取れたとき: 取れた数を出す' ($code -eq 0 -and $html.Contains('8社のうち6社'))
    Assert-True '一部だけ取れたとき: 理由を分けて出す' ($html.Contains('やまびこ工具(取得できず)') -and $html.Contains('ほしの通信(値が正しくない)'))
    Invoke-Run 'market-fail'
    Assert-True '全社だけ失敗: 画面は作り、取れなかったと出す' ($code -eq 0 -and $html.Contains('今回は一部を取れませんでした') -and $log.Contains('MARKET-ERROR'))

    # あぶない文字の入った会社名・市場・業種(架空)
    $x = '"</script><img src=x onerror=window.HACK=1>''"""'
    [IO.File]::WriteAllText((Join-Path $dir '東証上場会社一覧.csv'), "証券コード,会社名,市場,東証の業種`nA001,$x,$x,$x`nA002,みなと電機,プライム,電気機器`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $dir 'companies.csv'), "証券コード,会社名,業種,保有`nA001,$x,$x,保有`nA002,みなと電機,電気,0`n", $utf8)
    Invoke-Run 'ok'
    Assert-True 'あぶない文字: 画面は作れる' ($code -eq 0)
    Assert-True 'あぶない文字: タグとして入らない' (-not $html.Contains('<img src=x'))
    Assert-True 'あぶない文字: script の数が変わらない' ([regex]::Matches($html, '</script>').Count -eq 2)
    Assert-True '「0」と書いた会社は保有にならない' ([regex]::Matches($html, 'class="own">保有').Count -eq 1)
    "NG: $script:ng"
    if ($Keep) { "残した場所: $dir" }
} finally {
    $env:PATH = $path; Remove-Item Env:KABU_FAKE, Env:KABU_BIN, Env:KABU_SAMPLE -ErrorAction SilentlyContinue
    if (-not $Keep) { Remove-Item -LiteralPath $dir -Recurse -Force -Confirm:$false }
}
exit $script:ng
