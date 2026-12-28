# 登録した会社のランキングと「異常な動き」を作る。
#   -Demo     : 見本モード。架空の会社と架空の株価で画面を作る(通信も Claude も TradingView も使わない)。
#   -Test     : 部品の確認。架空の値だけを使う。最後に NG: 0 と出れば合格。
#   -RealData : 自分の TradingView で本物の値を見る。規約を自分で確かめた人だけが付ける。
#   -Detail   : 株価の入った要約もコンソールに出す。Claude に読ませると会話の記録に残るので注意。
# 株価はためない。取った値はメモリの中だけで使い、ランキング.html は毎回上書きする。
param([switch]$Test, [switch]$Demo, [switch]$RealData, [switch]$Detail)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$here = $PSScriptRoot
. (Join-Path $here 'lib.ps1')
if ($Test) { & (Join-Path $here 'test.ps1'); exit $LASTEXITCODE }
if (-not $Demo -and -not $RealData) {
    '本物の株価を見るには -RealData を付けてください。その前に TradingView の規約(27. MCP Server)を自分で確かめてください。'
    '  https://www.tradingview.com/policies/'
    '見本を見るだけなら -Demo を付けてください。'
    exit 2
}
$data = if ($Demo) { Join-Path $here 'sample' } else { $here }   # データの置き場所
$page = Join-Path $data 'ランキング.html'
$jst = [datetime]::UtcNow.AddHours(9); $now = $jst.ToString('yyyy年M月d日 HH:mm'); $session = Get-Session $jst
$saved = $false
try {
Clear-Leftover $data
foreach ($need in 'companies.csv', '東証上場会社一覧.csv') {
    if (-not (Test-Path -LiteralPath (Join-Path $data $need))) { throw "$need がありません。README の「自分が見たい会社で使う」を見てください。" }
}
$l = Read-Listed $data; $listed = $l.List; $names = $l.Names
$c = Read-Companies (Join-Path $data 'companies.csv') $names; $companies = $c.List; $warn = @($c.Warn)

# ---- 登録した会社の値 ----
if ($Demo) {
    $calls = @(Get-QuoteCalls $companies.Code)
    $got = Read-Stream (& (Join-Path $data 'make-sample.ps1') quotes $calls $TOOL_QUOTES) $TOOL_QUOTES $calls
} else { $got = & (Join-Path $here 'fetch.ps1') -Codes $companies.Code }
$time1 = [datetime]::UtcNow.AddHours(9).ToString('HH:mm')
$quotes = @{}; $problems = @()
foreach ($g in @($got)) {
    if ($g.Error) { $problems += $g.Error; continue }
    foreach ($p in $g.Data.PSObject.Properties) { if ($g.Input.symbols -contains $p.Name) { $quotes[$p.Name] = $p.Value } }
}
$rows = @(); $missing = @()
foreach ($c in $companies) {
    $q = $quotes['TSE:' + $c.Code]; $r = $null
    if ($null -ne $q) { $r = New-Row $c.Code $c.Name $c.Group $q.close $q.change $q.'Perf.YTD' $q.'Perf.W' $q.relative_volume_10d_calc $q.volume $q.'Volatility.M' }
    if ($null -ne $r) { $rows += $r; continue }
    $missing += [pscustomobject]@{ Code = $c.Code; Name = $c.Name; Group = $c.Group; Why = $(if ($null -eq $q) { '取得できず' } else { '値が正しくない' }) }
}
if ($rows.Count -eq 0 -or $rows.Count -lt $companies.Count * 2 / 3) { throw "株価を取れたのは $($companies.Count) 社のうち $($rows.Count) 社だけでした。$(($problems | Select-Object -Unique) -join ' / ')" }
$own = @{}; $companies | Where-Object { $_.Own } | ForEach-Object { $own[$_.Code] = ' <span class="own">保有</span>' }

# ---- 順位(取引のあった会社だけの中で付ける) ----
$traded = @($rows | Where-Object { $_.State -eq '取引あり' } | Sort-Object Change -Descending)
$idle = @($rows | Where-Object { $_.State -eq '取引なし' })
$byDay = @($traded) + @($idle)
$rank = 0; $ytdRank = @{}
$rows | Where-Object { $null -ne $_.Ytd } | Sort-Object Ytd -Descending | ForEach-Object { $rank++; $ytdRank[$_.Code] = $rank }
$odd = @($traded | Where-Object { $_.Flags.Count -gt 0 } | Sort-Object { [math]::Abs($_.Change) } -Descending)
$unsure = @($rows | Where-Object { $_.Unknown.Count -gt 0 })

# ---- 前の取引日の「理由」は使わない ----
$why = Join-Path $data 'reasons.csv'
if (-not $Demo -and (Test-Path -LiteralPath $why) -and (Get-Item -LiteralPath $why).LastWriteTimeUtc.AddHours(9) -lt $session.Day.AddHours(9)) { Remove-Item -LiteralPath $why -Confirm:$false }

# ---- 画面(HTML) ----
function Get-Link($r) { "<a href='https://jp.tradingview.com/symbols/TSE-$([Uri]::EscapeDataString($r.Code))/' target='_blank' rel='noopener noreferrer'>$(ConvertTo-Safe $r.Name) ($(ConvertTo-Safe $r.Code))</a>" }
function Get-Market($code) { if ($names[$code]) { ConvertTo-Safe $names[$code].'市場' } }
$day = $session.Day.ToString('M月d日')
$source = if ($Demo) { '<b>見本です。会社も株価もすべて架空です。</b>' } else { "データ: TradingView(遅れあり)・取引日の目安: $day(カレンダーからの推定)" }
$state = if ($Demo) { '' }
    elseif ($session.Open) { '<p class="warn"><b>取引時間中に作りました。途中の値なので、このあと変わります。</b></p>' }
    elseif (-not $session.TodayIsTradingDay) { "<p class='warn'><b>今日は市場が休みのはずです(推定)。</b>$day の値だと思われます。</p>" }
    else { '' }
$nonce = [guid]::NewGuid().ToString('N')   # この印のある <script> だけが動く
$made = if ($Demo) { 0 } else { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
$h = New-Object Text.StringBuilder
[void]$h.Append(@"
<!DOCTYPE html><html lang="ja"><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'nonce-$nonce'; base-uri 'none'; form-action 'none'"><meta name="viewport" content="width=device-width,initial-scale=1"><title>日本株ランキング</title>
<style>body{font-family:"Yu Gothic UI",Meiryo,sans-serif;max-width:960px;margin:0 auto;padding:24px 16px;color:#1d2430;background:#fff}
h1{font-size:24px;margin:0 0 4px}h2{font-size:18px;margin:32px 0 8px}p{margin:4px 0;color:#566}
table{border-collapse:collapse;width:100%;font-size:14px}th,td{padding:7px 8px;border-bottom:1px solid #e2e6ec;text-align:right;white-space:nowrap}
th{background:#f3f5f8;cursor:pointer;position:sticky;top:0}th.l,td.l{text-align:left;white-space:normal}.up{color:#0a7a4b}.down{color:#c22f2f}.odd td{background:#fff6dc}.box{overflow-x:auto}.price{font-weight:700}.none td{color:#667}@media(max-width:640px){body{padding:16px 8px}th,td{padding:7px 5px}#t th:nth-child(7),#t td:nth-child(7),#t th:nth-child(8),#t td:nth-child(8){display:none}}@media(max-width:460px){#t th:nth-child(5),#t td:nth-child(5),#t th:nth-child(9),#t td:nth-child(9){display:none}}@media(max-width:640px){#t th:nth-child(10),#t td:nth-child(10){display:none}}.tabs{display:flex;gap:8px;margin:16px 0 0}.tabs button{font:inherit;padding:8px 16px;border:1px solid #b9c1cd;border-radius:6px;background:#fff;color:inherit;cursor:pointer}.tabs button.on{background:#24489a;border-color:#24489a;color:#fff}.bar{display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin:20px 0 8px}.bar input[type=search],.bar select{font:inherit;padding:8px 10px;border:1px solid #b9c1cd;border-radius:6px;background:#fff;color:inherit;min-width:0;max-width:100%}.bar input[type=search]{flex:1 1 220px}[hidden]{display:none!important}td a{color:inherit;text-decoration:underline;text-decoration-color:#9fb3d9;text-underline-offset:3px}td a:hover{color:#24489a;text-decoration-color:currentColor}.more{font:inherit;font-size:12px;line-height:1.4;padding:2px 8px;margin-left:2px;border:1px solid #9fb3d9;border-radius:5px;background:#fff;color:#24489a;cursor:pointer;white-space:nowrap}.more:hover{background:#e4ecfb}.more:focus-visible,#info button:focus-visible{outline:2px solid #24489a;outline-offset:2px}#info{width:min(560px,calc(100vw - 32px));max-height:85vh;overflow:hidden auto;box-sizing:border-box;border:1px solid #b9c1cd;border-radius:10px;padding:20px 24px;color:#1d2430;background:#fff}#info::backdrop{background:rgba(20,28,45,.45)}#info h2{margin:0}#info h3{font-size:15px;margin:18px 0 4px}#info p,#info li{font-size:15px;line-height:1.7;color:#1d2430}#info .sub{font-size:13px;color:#566}#info .lead{font-weight:700;margin-top:12px}#info ul{margin:0;padding-left:20px}#info a{color:#24489a;margin-right:16px}#info button{font:inherit;margin-top:18px;padding:8px 20px;border:1px solid #24489a;border-radius:6px;background:#24489a;color:#fff;cursor:pointer}.why{margin-top:3px;font-size:13px;line-height:1.5;color:#3c4657}.own{font-size:11px;background:#e4ecfb;color:#24489a;border-radius:4px;padding:1px 5px;white-space:nowrap}.warn{background:#fff6dc;border:1px solid #d9b34a;color:#5c4300;padding:8px 14px;border-radius:6px;margin:8px 0}</style></head><body>
<!--FAIL--><!--/FAIL--><p id="old" class="warn" hidden></p>
<h1>日本株ランキング</h1><p>$now に作成・$source</p><p>株価を取れた会社: $($companies.Count)社のうち$($rows.Count)社($time1 に取得)</p>$state
"@)
if ($missing.Count) { [void]$h.Append("<p class='warn'><b>$($missing.Count)社は株価がありません。</b>$(ConvertTo-Safe (($missing | ForEach-Object { "$($_.Name)($($_.Why))" }) -join '、'))</p>") }
[void]$h.Append("<div class='tabs'><button id='tab1' class='on'>ランキング $($companies.Count)社</button><button id='tab2'>東証の全社 $('{0:#,0}' -f $listed.Count)社</button></div><div id='v1'><h2>異常な動き</h2>")
if ($odd.Count -eq 0) { [void]$h.Append('<p>基準に当てはまる会社は見つかりませんでした。</p>') }
else {
    [void]$h.Append('<p>「理由」は、出典と日付のある報道の短いまとめです。どちらかがないものは「未確認」と書いています。</p><div class="box"><table id="o"><tr><th class="l">会社名</th><th>株価</th><th>前日比</th><th class="l">異常な動きと理由</th></tr>')
    foreach ($r in $odd) { [void]$h.Append("<tr><td class='l'>$(Get-Link $r)</td><td class='price'>$(Format-Yen $r.Close)</td><td class='$(Get-Tone $r.Change)'>$(Format-Pct $r.Change)</td><td class='l' data-c='$(ConvertTo-Safe $r.Code)'>$(ConvertTo-Safe ($r.Flags -join '・'))</td></tr>") }
    [void]$h.Append('</table></div>')
}
if ($unsure.Count) { [void]$h.Append("<p>値が足りず、判定の一部ができなかった会社: $(ConvertTo-Safe (($unsure | ForEach-Object { "$($_.Name)($($_.Unknown -join '・'))" }) -join '、'))</p>") }
[void]$h.Append("<h2>$($companies.Count)社の株価(前日比の順)</h2><p>順位は、取引のあった$($traded.Count)社の中の順位です。年初来順位は、値のある${rank}社の中の順位です。見出しを押すと並べ替えできます。黄色は異常な動き、「保有」は保有銘柄です。会社名を押すとTradingView、「説明」を押すと何の会社かが開きます。</p>")
[void]$h.Append('<div class="box"><table id="t"><thead><tr><th>順位</th><th class="l">会社名</th><th>株価</th><th>前日比</th><th>1週間</th><th>年初来</th><th>年初来順位</th><th>出来高(倍)</th><th class="l">業種</th><th class="l">市場</th></tr></thead><tbody>')
$n = 0
foreach ($r in $byDay) {
    $cls = if ($r.Flags.Count) { ' class="odd"' } else { '' }
    if ($r.State -eq '取引あり') { $n++; $no = $n; $vol = Format-Times $r.RelVol } else { $no = '-'; $vol = '取引なし' }
    $yr = if ($ytdRank[$r.Code]) { $ytdRank[$r.Code] } else { '-' }
    [void]$h.Append("<tr$cls><td>$no</td><td class='l'>$(Get-Link $r)$($own[$r.Code])</td><td class='price'>$(Format-Yen $r.Close)</td><td class='$(Get-Tone $r.Change)'>$(Format-Pct $r.Change)</td><td class='$(Get-Tone $r.Week)'>$(Format-Pct $r.Week)</td><td class='$(Get-Tone $r.Ytd)'>$(Format-Pct $r.Ytd)</td><td>$yr</td><td>$vol</td><td class='l'>$(ConvertTo-Safe $r.Group)</td><td class='l'>$(Get-Market $r.Code)</td></tr>")
}
foreach ($m in $missing) { [void]$h.Append("<tr class='none'><td>-</td><td class='l'>$(Get-Link $m)$($own[$m.Code])</td><td class='price'>データなし</td><td>-</td><td>-</td><td>-</td><td>-</td><td>-</td><td class='l'>$(ConvertTo-Safe $m.Group)</td><td class='l'>$(Get-Market $m.Code)</td></tr>") }
[void]$h.Append("</tbody></table></div><p>異常な動きの基準: 前日比±$LIMIT_CHANGE%以上 / 出来高が10日平均の${LIMIT_VOLUME}倍以上(株価×出来高の概算が$($MIN_VALUE_YEN / 10000)万円以上のとき) / ふだんの1日の値幅の${LIMIT_VOLA}倍以上(前日比±$MIN_CHANGE_V%以上のとき)。</p><p>株式分割や配当の権利落ちでも、大きく動いたように見えることがあります。反対に、見つけられない動きもあります。まちがいが入っているかもしれません。売買をすすめるものではありません。</p>")
[void]$h.Append("<script nonce='$nonce'>const MADE=$made;")
[void]$h.Append(@'
if(MADE&&Date.now()-MADE>20*36e5){const p=document.getElementById('old');p.textContent='この画面は'+Math.floor((Date.now()-MADE)/36e5)+'時間前に作ったものです。いまの値ではありません。';p.hidden=false}
document.querySelectorAll('#t th').forEach((th,i)=>{let d=1;th.onclick=()=>{const b=document.querySelector('#t tbody');const v=r=>{const s=r.cells[i].textContent;const x=parseFloat(s.replace(/[,%+円倍]/g,''));return i==1||i>=8?s:isNaN(x)?null:x};
[...b.rows].sort((p,q)=>{const x=v(p),y=v(q);if(x===null||y===null)return (x===null)-(y===null);return (x>y?1:x<y?-1:0)*d}).forEach(r=>b.append(r));d=-d}})</script>
'@)
. (Join-Path $here 'list-view.ps1')
$x = Add-Extras $h.ToString() $data $names
Save-Page $page $x.Html
$saved = $true
} catch {
    "ERROR: $($_.Exception.Message)"
    if (-not $saved) {
        try { Set-FailNote $page $now; 'ランキングは更新していません。前の画面があれば、いちばん上に「古い」と書きました。' }
        catch { "前の画面に印を付けられませんでした: $($_.Exception.Message)" }
    }
    exit 1
}

# ---- 要約(株価は -Detail を付けたときだけ) ----
"作成: $now$(if (-not $Demo) { " / 取引日の目安: $day(推定)" }) / 取得: $($companies.Count) 社のうち $($rows.Count) 社"
if ($session.Open -and -not $Demo) { '取引時間中の途中の値です。' }
if (-not $session.TodayIsTradingDay -and -not $Demo) { "HOLIDAY: 今日は市場が休みのはずです(カレンダーからの推定)。$day の値だと思われます。" }
$missing | ForEach-Object { "データなし: $($_.Code) $($_.Name)($($_.Why))" }
$warn | ForEach-Object { "注意: $_" }
$x.Log
"異常な動き: 登録した会社 $($odd.Count) 社 / 全社の上位・下位・出来高急増の中 $($mkOdd.Count) 社"
if ($mkErrors.Count) { "MARKET-ERROR: $($mkErrors -join ' / ')" }
"画面: $page"
if ($Detail) {
    "上昇 $(@($traded | Where-Object { $_.Change -gt 0 }).Count) 社 / 下落 $(@($traded | Where-Object { $_.Change -lt 0 }).Count) 社"
    '登録した会社の異常な動き:'; $odd | ForEach-Object { "  $($_.Name)($($_.Code)) $(Format-Pct $_.Change) $(Format-Yen $_.Close) [$($_.Flags -join '・')]" }
    '全社の異常な動き 大きい順に10社:'; $mkOdd | Select-Object -First 10 | ForEach-Object { "  $($_.Name)($($_.Code)) $(Format-Pct $_.Change) $(Format-Yen $_.Close) [$($_.Flags -join '・')]" }
    $target = @(@($odd) + @($mkOdd | Select-Object -First 20) | Sort-Object Code -Unique | Sort-Object { [math]::Abs($_.Change) } -Descending)
    "理由を調べる会社($($target.Count)社): " + (($target | ForEach-Object { "$($_.Code) $($_.Name) $(Format-Pct $_.Change)" }) -join ' / ')
    $aboutFile = Join-Path $data 'about.txt'; $known = @(if (Test-Path -LiteralPath $aboutFile) { [IO.File]::ReadAllLines($aboutFile, $utf8) | Where-Object { $_ -match '^[0-9A-Z]{4}\|' } | ForEach-Object { $_.Substring(0, 4) } })
    $noAbout = @(@($target) + @($rows) | Where-Object { $_.Code -notin $known } | Sort-Object Code -Unique)
    "説明を書く会社($($noAbout.Count)社): " + (($noAbout | ForEach-Object { "$($_.Code) $($_.Name)" }) -join ' / ')
    '年初来 上位5:'; $rows | Where-Object { $null -ne $_.Ytd } | Sort-Object Ytd -Descending | Select-Object -First 5 | ForEach-Object { "  $($_.Name)($($_.Code)) $(Format-Pct $_.Ytd) $(Format-Yen $_.Close)" }
    '前日比 上位5:';$traded | Select-Object -First 5 | ForEach-Object { "  $($_.Name)($($_.Code)) $(Format-Pct $_.Change) $(Format-Yen $_.Close)" }
    '前日比 下位5:'; $traded | Select-Object -Last 5 | Sort-Object Change | ForEach-Object { "  $($_.Name)($($_.Code)) $(Format-Pct $_.Change) $(Format-Yen $_.Close)" }
}
exit 0
