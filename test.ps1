# 部品の確認。すべて架空の値で、通信もしない。make-ranking.ps1 -Test から呼ばれる。最後に NG: 0 と出れば合格。
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib.ps1')
$script:ng = 0; $script:count = 0
function Assert-Same($name, $got, $want) {
    $script:count++; $ok = [string]$got -ceq [string]$want; if (-not $ok) { $script:ng++ }
    '{0} {1}: [{2}]{3}' -f $(if ($ok) { 'OK' } else { 'NG' }), $name, $got, $(if ($ok) { '' } else { " 正しくは [$want]" })
}
function Assert-Stop($name, $block, $word) {
    $m = '止まらなかった'; try { $null = & $block } catch { $m = $_.Exception.Message }
    Assert-Same $name ($m.Contains($word)) $true
}
function Get-TestFlags($close, $change, $ytd, $week, $rel, $vol, $vola) { $r = New-Row 'T001' 'a' '' $close $change $ytd $week $rel $vol $vola; if ($null -eq $r) { 'データなし' } else { $r.Flags -join '・' } }

'== 異常な動きの判定(株価, 前日比, 年初来, 1週間, 出来高の倍率, 出来高, 値幅)'
Assert-Same '急騰' (Get-TestFlags 1000 7.0 0 0 1 100000 5) '急騰'
Assert-Same '急落' (Get-TestFlags 1000 (-8.0) 0 0 1 100000 5) '急落'
Assert-Same '基準の少し下' (Get-TestFlags 1000 6.9 0 0 2.9 100000 5) ''
Assert-Same '出来高だけ' (Get-TestFlags 1000 1.0 0 0 3.0 100000 5) '出来高 3.0倍'
Assert-Same '出来高・小さい取引' (Get-TestFlags 100 1.0 0 0 9.0 1000 5) ''
Assert-Same '静かな株の大きな動き' (Get-TestFlags 1000 (-4.5) 0 0 1 100000 1.5) 'ふだんの値幅の 3.0倍'
Assert-Same '静かな株の小さな動き' (Get-TestFlags 1000 2.9 0 0 1 100000 0.5) ''
Assert-Same '境目 -7.0' (Get-TestFlags 1000 (-7.0) 0 0 1 100000 5) '急落'
Assert-Same '境目 売買代金ちょうど1000万円' (Get-TestFlags 100 1.0 0 0 3.0 100000 5) '出来高 3.0倍'
Assert-Same '境目 売買代金1000万円の少し下' (Get-TestFlags 100 1.0 0 0 3.0 99999 5) ''
Assert-Same '境目 前日比3.0で値幅3倍' (Get-TestFlags 1000 3.0 0 0 1 100000 1.0) 'ふだんの値幅の 3.0倍'

'== 足りない値・おかしい値(0 と同じにしない)'
Assert-Same '株価なし' (Get-TestFlags $null 8 0 0 1 100000 5) 'データなし'
Assert-Same '株価0' (Get-TestFlags 0 8 0 0 1 100000 5) 'データなし'
Assert-Same '株価がマイナス' (Get-TestFlags (-5) 8 0 0 1 100000 5) 'データなし'
Assert-Same '株価が文字' (Get-TestFlags '1000' 8 0 0 1 100000 5) 'データなし'
Assert-Same '前日比なし' (Get-TestFlags 1000 $null 0 0 1 100000 5) 'データなし'
Assert-Same '前日比がNaN' (Get-TestFlags 1000 ([double]::NaN) 0 0 1 100000 5) 'データなし'
Assert-Same '前日比が true' (Get-TestFlags 1000 $true 0 0 1 100000 5) 'データなし'
$r = New-Row 'T001' 'a' '' 1000 8.0 $null $null $null $null $null
Assert-Same '出来高なしでも急騰は分かる' ($r.Flags -join '・') '急騰'
Assert-Same '足りない値の名前' ($r.Unknown -join '・') '出来高・値幅'
Assert-Same '年初来なしは 0 にしない' (Format-Pct $r.Ytd) '-'
Assert-Same '倍率なしは 0 にしない' (Format-Times $r.RelVol) '-'
$r = New-Row 'T001' 'a' '' 1000 0 1 1 0 0 1
Assert-Same '出来高0は取引なし' $r.State '取引なし'
Assert-Same '取引なしは判定しない' (Get-TestFlags 1000 9.0 0 0 5 0 1) ''

'== 保有・証券コード・会社の一覧'
foreach ($p in @('保有', $true), @('1', $true), @('○', $true), @('TRUE', $true), @('', $false), @('0', $false), @('false', $false), @('なし', $false)) { Assert-Same "保有の欄「$($p[0])」" (ConvertTo-Owned $p[0]) $p[1] }
Assert-Same '保有の欄 分からない書き方' ($null -eq (ConvertTo-Owned 'たぶん')) $true
foreach ($p in @('7203', $true), @('130A', $true), @('720', $false), @('72033', $false), @('130a', $false), @("7203`n", $false), @('72"3', $false), @('７２０３', $false)) { Assert-Same "コード「$(([string]$p[0]).Trim())」" (Test-Code $p[0]) $p[1] }
$dir = Join-Path ([IO.Path]::GetTempPath()) ('kabu-test-' + [guid]::NewGuid().ToString('N')); $null = New-Item -ItemType Directory $dir
try {
    $csv = Join-Path $dir 'companies.csv'
    [IO.File]::WriteAllText($csv, "証券コード,会社名,業種,保有`nA001,青空ベーカリー,パン,0`nA001,青空ベーカリー,パン,保有`nA002,まったく別の会社,電気,保有`nA2,短い,電気,`nZ999,一覧にない,電気,たぶん`n", $utf8)
    $names = @{ A001 = [pscustomobject]@{ '会社名' = '青空ベーカリー' }; A002 = [pscustomobject]@{ '会社名' = 'みなと電機' } }
    $c = Read-Companies $csv $names
    Assert-Same '使える会社' ($c.List.Code -join ',') 'A001,A002,Z999'
    Assert-Same '保有は A002 だけ' (($c.List | Where-Object { $_.Own }).Code -join ',') 'A002'
    Assert-Same '注意の数(重複・名前ちがい・コード・一覧にない・保有)' $c.Warn.Count 5
    [IO.File]::WriteAllText($csv, "コード,会社名`nA001,a`n", $utf8)
    Assert-Stop '見出しがちがう' { Read-Companies $csv $names } '見出し'

    '== 画面に入れる文字・URL'
    $evil = '</script><img src=x onerror=alert(1)>''"&/*R*/' + [char]0x2028
    Assert-Same 'HTMLの変換' (ConvertTo-Safe "<b a='1'>&`"") '&lt;b a=&#39;1&#39;&gt;&amp;&quot;'
    $j = ConvertTo-SafeJson ([ordered]@{ A001 = @($evil, '') })
    Assert-Same 'JSONに危ない文字がない' ($j -match '[<>&\u2028]|/\*|\*/') $false
    Assert-Same 'JSONを戻すと元どおり' (($j | ConvertFrom-Json).A001[0] -ceq $evil) $true
    foreach ($p in @('https://example.com/a?b=1', 'https://example.com/a?b=1'), @('http://example.com/', ''), @('javascript:alert(1)', ''), @('https://', ''), @('https://a@example.com/', ''), @('https://example.com/"onclick=1', ''), @('https://192.168.0.1/', ''), @('https:example', '')) { Assert-Same "URL $($p[0])" (ConvertTo-SafeUrl $p[0]) $p[1] }
    $why = Join-Path $dir 'reasons.csv'
    [IO.File]::WriteAllText($why, "コード,理由,出典,日付`nA001,よい知らせ,https://example.com/1,2026-12-28`nA002,日付がおかしい,https://example.com/2,きのう`nA003,悪いURL,javascript:alert(1),2026-12-28`nA004,出典なし,,`n", $utf8)
    $x = Read-Reasons $why
    Assert-Same '理由 使う行' (@($x.Map.Keys) -join ',') 'A001,A002,A004'
    Assert-Same '理由 おかしい日付は空' $x.Map['A002'][2] ''

    '== 会社の説明'
    Assert-Same '名前と記事が同じ' (Test-WikiMatch 'みなと電機' 'みなと電機' '株式会社みなと電機は、日本の会社。') $true
    Assert-Same '別の会社の記事' (Test-WikiMatch 'みなと電機' 'さざなみ食品' 'さざなみ食品株式会社は、日本の食品会社。') $false
    Assert-Same '会社ではない記事' (Test-WikiMatch 'みなと' 'みなと' 'みなとは、船がとまる場所。') $false

    '== 画面のファイル'
    $page = Join-Path $dir 'p.html'; $ok = '<!--FAIL--><!--/FAIL--><h1>/*R*/{}/*R*//*B*/{}/*B*//*W*/{}/*W*/</html>'
    Save-Page $page $ok
    Assert-Stop 'こわれた画面は保存しない' { Save-Page $page '<h1>途中まで' } '画面の形'
    Assert-Same '前の画面はそのまま' ([IO.File]::ReadAllText($page) -ceq $ok) $true
    Set-FailNote $page '1回目'; Set-FailNote $page '2回目<b>'
    $t = [IO.File]::ReadAllText($page)
    Assert-Same '失敗の印は1つだけ' ([regex]::Matches($t, 'の更新に失敗しました').Count) 1
    Assert-Same '失敗の印は新しいほう' $t.Contains('2回目&lt;b&gt;') $true
    foreach ($f in 'raw.jsonl', 'raw-market.jsonl', 'last-mark.txt') { [IO.File]::WriteAllText((Join-Path $dir $f), 'x') }
    $null = Clear-Leftover $dir
    Assert-Same '残ったファイルを消す' (@(Get-ChildItem $dir | Where-Object { $_.Name -match 'raw|mark|tmp' }).Count) 0
} finally { Remove-Item -LiteralPath $dir -Recurse -Force -Confirm:$false }

'== 取引日の目安'
foreach ($p in @('2026-12-28 16:30', '2026-12-28'), @('2026-12-28 08:00', '2026-12-25'), @('2026-12-27 12:00', '2026-12-25'), @('2027-01-03 12:00', '2026-12-30'), @('2027-01-04 10:00', '2027-01-04'), @('2026-05-06 16:00', '2026-05-01'), @('2026-09-23 16:00', '2026-09-18'), @('2027-03-22 16:00', '2027-03-19')) { Assert-Same "$($p[0]) のとき" (Get-Session ([datetime]$p[0])).Day.ToString('yyyy-MM-dd') $p[1] }
Assert-Same '取引時間中' (Get-Session ([datetime]'2026-12-28 10:00')).Open $true
Assert-Same '取引が終わったあと' (Get-Session ([datetime]'2026-12-28 15:30')).Open $false

'== Claude の返事の確認'
$tool = $TOOL_QUOTES; $calls = @(Get-QuoteCalls @('A001', 'A002'))
function New-Use($id, $in, $name = $tool) { @{ type = 'assistant'; message = @{ content = @(@{ type = 'tool_use'; id = $id; name = $name; input = $in }) } } | ConvertTo-Json -Depth 9 -Compress }
function New-Answer($id, $text, $bad = $false) { @{ type = 'user'; message = @{ content = @(@{ type = 'tool_result'; tool_use_id = $id; content = $text; is_error = $bad }) } } | ConvertTo-Json -Depth 9 -Compress }
$end = '{"type":"result","subtype":"success","is_error":false}'; $data = '{"data":{"TSE:A001":{"close":100,"change":1}}}'
Assert-Same '正しい返事' (Read-Stream @((New-Use 'a' $calls[0]), (New-Answer 'a' $data), $end) $tool $calls)[0].Data.'TSE:A001'.close 100
$asText = @{}; foreach ($k in $calls[0].Keys) { $asText[$k] = ConvertTo-Json -InputObject $calls[0][$k] -Compress }
Assert-Same '一覧が文字で渡っても中身が同じならよい' (Read-Stream @((New-Use 'a' $asText), (New-Answer 'a' $data), $end) $tool $calls)[0].Data.'TSE:A001'.close 100
$asText.symbols = '["TSE:A001","TSE:A009"]'
Assert-Stop '文字で渡って中身がちがう' { Read-Stream @((New-Use 'a' $asText), $end) $tool $calls } '頼んだ内容とちがう'
Assert-Same '呼び出しなし'(Read-Stream @($end) $tool $calls)[0].Error '呼び出されませんでした'
Assert-Same 'エラーの返事' (Read-Stream @((New-Use 'a' $calls[0]), (New-Answer 'a' 'rate limit' $true), $end) $tool $calls)[0].Error 'TradingView からエラーが返りました'
Assert-Same 'JSONでない返事' (Read-Stream @((New-Use 'a' $calls[0]), (New-Answer 'a' 'こわれた{'), $end) $tool $calls)[0].Error 'TradingView の返事が予定の形ではありません'
Assert-Same '道具を探すだけなら止めない' (Read-Stream @((New-Use 's' @{ query = 'x' } 'ToolSearch'), (New-Answer 's' ''), (New-Use 'a' $calls[0]), (New-Answer 'a' $data), $end) $tool $calls)[0].Data.'TSE:A001'.close 100
Assert-Stop '予定外の機能' { Read-Stream @((New-Use 'a' @{} 'mcp__tradingview__other'), $end) $tool $calls } '予定していない機能'
Assert-Stop '頼んだ会社とちがう' { Read-Stream @((New-Use 'a' @(Get-QuoteCalls @('A009'))[0]), $end) $tool $calls } '頼んだ内容とちがう'
Assert-Stop '2回呼んだ' { Read-Stream @((New-Use 'a' $calls[0]), (New-Use 'b' $calls[0]), $end) $tool $calls } '2回以上'
Assert-Stop '途中で切れた' { Read-Stream @((New-Use 'a' $calls[0])) $tool $calls } '途中で終わって'
Assert-Stop '行がこわれている' { Read-Stream @('{"type":') $tool $calls } 'JSONの形'
Assert-Stop 'エラーで終わった' { Read-Stream @('{"type":"result","subtype":"error_max_turns","is_error":true}') $tool $calls } 'エラーで終わりました'
Assert-Stop '形のちがうコードは頼まない' { Get-QuoteCalls @('A001","x') } '証券コードの形'
Assert-Same '45社ずつに分ける' @(Get-QuoteCalls @(1000..1099 | ForEach-Object { "$_" })).Count 3
Assert-Same '全社は3回だけ' @(Get-MarketCalls).Count 3

"確認した数: $script:count"
"NG: $script:ng"
exit $script:ng
