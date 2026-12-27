# 登録した会社のランキングと「異常な動き」を作る。
#   -Test : 判定の確認用。取得せず、作り物の値で判定だけを試す。
#   -Demo : 見本モード。架空の会社と架空の株価で画面を作る(TradingView も Claude も使わない)。
# TradingView の規約により株価はためない。ランキング.html は毎回上書きし、raw.jsonl は消す。
param([switch]$Test, [switch]$Demo)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$here = $PSScriptRoot
$data = if ($Demo) { Join-Path $here 'sample' } else { $here }   # データの置き場所
$utf8 = New-Object Text.UTF8Encoding($false)

# ---- 判定の基準(変えるときはここ) ----
$LIMIT_CHANGE   = 7.0        # 前日比 ±7% 以上
$LIMIT_VOLUME   = 3.0        # 出来高が 10日平均の3倍以上
$LIMIT_VOLA     = 3.0        # ふだんの1日の値幅(1か月平均)の3倍以上動いた
$MIN_CHANGE_V   = 3.0        #   ただし前日比 ±3% 未満は対象外
$MIN_VALUE_YEN  = 10000000   # 出来高の判定は、売買代金1000万円以上の会社だけ

function Get-Flags($r) {
    $f = @()
    $abs = [math]::Abs($r.Change)
    if ($abs -ge $LIMIT_CHANGE) { $f += $(if ($r.Change -gt 0) { '急騰' } else { '急落' }) }
    if ($r.RelVol -ge $LIMIT_VOLUME -and $r.Close * $r.Volume -ge $MIN_VALUE_YEN) { $f += ('出来高 {0:0.0}倍' -f $r.RelVol) }
    if ($r.Vola -gt 0 -and $abs -ge $MIN_CHANGE_V -and $abs / $r.Vola -ge $LIMIT_VOLA) { $f += ('ふだんの値幅の {0:0.0}倍' -f ($abs / $r.Vola)) }
    , $f
}
function New-Row($code, $name, $group, $close, $change, $ytd, $week, $rel, $vol, $vola) {
    $r = [pscustomobject]@{ Code = $code; Name = $name; Group = $group; Close = [double]$close; Change = [double]$change
        Ytd = $ytd; Week = $week; RelVol = [double]$rel; Volume = [double]$vol; Vola = [double]$vola; Flags = @() }
    $r.Flags = Get-Flags $r
    $r
}

if ($Test) {
    $cases = @(
        @('急騰',              (New-Row 'T1' 'a' '' 1000  7.0 0 0 1 100000 5), '急騰'),
        @('急落',              (New-Row 'T2' 'b' '' 1000 -8.0 0 0 1 100000 5), '急落'),
        @('基準の少し下',      (New-Row 'T3' 'c' '' 1000  6.9 0 0 2.9 100000 5), ''),
        @('出来高だけ',        (New-Row 'T4' 'd' '' 1000  1.0 0 0 3.0 100000 5), '出来高 3.0倍'),
        @('出来高・小さい取引', (New-Row 'T5' 'e' '' 100   1.0 0 0 9.0 1000 5), ''),
        @('静かな株の大きな動き', (New-Row 'T6' 'f' '' 1000 -4.5 0 0 1 100000 1.5), 'ふだんの値幅の 3.0倍'),
        @('静かな株の小さな動き', (New-Row 'T7' 'g' '' 1000 2.9 0 0 1 100000 0.5), '')
    )
    $ng = 0
    foreach ($c in $cases) {
        $got = $c[1].Flags -join '・'
        $ok = $got -eq $c[2]; if (-not $ok) { $ng++ }
        '{0} {1}: [{2}]' -f $(if ($ok) { 'OK' } else { 'NG' }), $c[0], $got
    }
    "NG: $ng"; exit $ng
}

foreach ($need in 'companies.csv', '東証上場会社一覧.csv') {
    if (-not (Test-Path -LiteralPath (Join-Path $data $need))) { "ERROR: $need がありません。README の「自分の会社で使う」を見てください。"; exit 1 }
}

# ---- 取得 ----
$raw = Join-Path $data 'raw.jsonl'
if (Test-Path -LiteralPath $raw) { Remove-Item -LiteralPath $raw -Confirm:$false }
if ($Demo) { & (Join-Path $data 'make-sample.ps1') } else { $null = & (Join-Path $here 'fetch.ps1') }
$quotes = @{}; $problems = @()
foreach ($line in [IO.File]::ReadAllLines($raw, $utf8)) {
    if (-not $line.StartsWith('{')) { continue }
    $o = $line | ConvertFrom-Json
    if ($o.type -ne 'user') { continue }
    foreach ($c in @($o.message.content)) {
        if ($c.type -ne 'tool_result') { continue }
        $text = if ($c.content -is [string]) { $c.content } else { (@($c.content) | Where-Object { $_.type -eq 'text' } | ForEach-Object { $_.text }) -join '' }
        if ($text -notlike '{*') { if ($text) { $problems += $text }; continue }
        $d = $text | ConvertFrom-Json
        if ($d.data) { foreach ($p in $d.data.PSObject.Properties) { $quotes[$p.Name] = $p.Value } }
        else { $problems += $text }
    }
}
Remove-Item -LiteralPath $raw -Confirm:$false

$market = @{}
$listed = @(Import-Csv -LiteralPath (Join-Path $data '東証上場会社一覧.csv') -Encoding UTF8)
foreach ($c in $listed) { $market[$c.'証券コード'] = $c.'市場' }
$own = @{}; $kind = @{}
$companies = @(Import-Csv -LiteralPath (Join-Path $data 'companies.csv') -Encoding UTF8)
$rows = @(); $missing = @()
foreach ($c in $companies) {
    if ($c.'保有') { $own[$c.'証券コード'] = ' <span class="own">保有</span>' }
    $kind[$c.'会社名'] = $c.'業種'
    $q = $quotes['TSE:' + $c.'証券コード']
    if ($null -eq $q -or $null -eq $q.close -or $null -eq $q.change) { $missing += $c.'会社名'; continue }
    $rows += New-Row $c.'証券コード' $c.'会社名' $c.'業種' $q.close $q.change $q.'Perf.YTD' $q.'Perf.W' $q.relative_volume_10d_calc $q.volume $q.'Volatility.M'
}
if ($rows.Count -eq 0 -or $rows.Count -lt $companies.Count * 2 / 3) {
    "ERROR: 株価を取れたのは $($rows.Count) 社だけでした。ランキングは更新していません。"
    $problems | Select-Object -First 3 | ForEach-Object { '理由: ' + $_.Substring(0, [math]::Min(300, $_.Length)) }
    exit 1
}

# ---- 休場日の見分け(株価ではなく、照合用の短い印だけを残す) ----
$sig = ($rows | Sort-Object Code | ForEach-Object { "$($_.Code):$($_.Close):$($_.Volume)" }) -join '|'
$hash = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($utf8.GetBytes($sig))).Replace('-', '')
$mark = Join-Path $data 'last-mark.txt'
$same = -not $Demo -and (Test-Path -LiteralPath $mark) -and ([IO.File]::ReadAllText($mark).Trim() -eq $hash)
[IO.File]::WriteAllText($mark, $hash, $utf8)

$byDay = @($rows | Sort-Object Change -Descending)
$rank = 0; $ytdRank = @{}
$rows | Where-Object { $null -ne $_.Ytd } | Sort-Object { [double]$_.Ytd } -Descending | ForEach-Object { $rank++; $ytdRank[$_.Code] = $rank }
$odd = @($byDay | Where-Object { $_.Flags.Count -gt 0 } | Sort-Object { [math]::Abs($_.Change) } -Descending)

# ---- 画面(HTML) ----
function Format-Pct($v) { if ($null -eq $v) { '-' } else { '{0:+0.0;-0.0;0.0}%' -f [double]$v } }
function Get-Tone($v) { if ([double]$v -gt 0) { 'up' } elseif ([double]$v -lt 0) { 'down' } else { '' } }
function ConvertTo-Safe($s) { [Net.WebUtility]::HtmlEncode([string]$s) }
function Get-Link($r) { "<a href='https://jp.tradingview.com/symbols/TSE-$($r.Code)/' target='_blank' rel='noopener noreferrer'>$(ConvertTo-Safe $r.Name) ($($r.Code))</a>" }
$now = Get-Date -Format 'yyyy年M月d日 HH:mm'
$source = if ($Demo) { '<b>見本です。会社も株価もすべて架空です。</b>' } else { 'データ: TradingView(直近の取引日・遅れあり)' }
$h = New-Object Text.StringBuilder
[void]$h.Append(@"
<!DOCTYPE html><html lang="ja"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>日本株ランキング</title>
<style>body{font-family:"Yu Gothic UI",Meiryo,sans-serif;max-width:960px;margin:0 auto;padding:24px 16px;color:#1d2430;background:#fff}
h1{font-size:24px;margin:0 0 4px}h2{font-size:18px;margin:32px 0 8px}p{margin:4px 0;color:#566}
table{border-collapse:collapse;width:100%;font-size:14px}th,td{padding:7px 8px;border-bottom:1px solid #e2e6ec;text-align:right;white-space:nowrap}
th{background:#f3f5f8;cursor:pointer;position:sticky;top:0}th.l,td.l{text-align:left;white-space:normal}.up{color:#0a7a4b}.down{color:#c22f2f}.odd td{background:#fff6dc}.box{overflow-x:auto}.price{font-weight:700}.none td{color:#889}@media(max-width:640px){body{padding:16px 8px}th,td{padding:7px 5px}#t th:nth-child(7),#t td:nth-child(7),#t th:nth-child(8),#t td:nth-child(8){display:none}}@media(max-width:460px){#t th:nth-child(5),#t td:nth-child(5),#t th:nth-child(9),#t td:nth-child(9){display:none}}@media(max-width:640px){#t th:nth-child(10),#t td:nth-child(10){display:none}}.tabs{display:flex;gap:8px;margin:16px 0 0}.tabs button{font:inherit;padding:8px 16px;border:1px solid #b9c1cd;border-radius:6px;background:#fff;color:inherit;cursor:pointer}.tabs button.on{background:#24489a;border-color:#24489a;color:#fff}.bar{display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin:20px 0 8px}.bar input[type=search],.bar select{font:inherit;padding:8px 10px;border:1px solid #b9c1cd;border-radius:6px;background:#fff;color:inherit;min-width:0;max-width:100%}.bar input[type=search]{flex:1 1 220px}[hidden]{display:none!important}td a{color:inherit;text-decoration:underline;text-decoration-color:#9fb3d9;text-underline-offset:3px}td a:hover{color:#24489a;text-decoration-color:currentColor}.more{font:inherit;font-size:12px;line-height:1.4;padding:2px 8px;margin-left:2px;border:1px solid #9fb3d9;border-radius:5px;background:#fff;color:#24489a;cursor:pointer;white-space:nowrap}.more:hover{background:#e4ecfb}.more:focus-visible,#info button:focus-visible{outline:2px solid #24489a;outline-offset:2px}#info{width:min(560px,calc(100vw - 32px));max-height:85vh;overflow:hidden auto;box-sizing:border-box;border:1px solid #b9c1cd;border-radius:10px;padding:20px 24px;color:#1d2430;background:#fff}#info::backdrop{background:rgba(20,28,45,.45)}#info h2{margin:0}#info h3{font-size:15px;margin:18px 0 4px}#info p,#info li{font-size:15px;line-height:1.7;color:#1d2430}#info .sub{font-size:13px;color:#566}#info .lead{font-weight:700;margin-top:12px}#info ul{margin:0;padding-left:20px}#info a{color:#24489a;margin-right:16px}#info button{font:inherit;margin-top:18px;padding:8px 20px;border:1px solid #24489a;border-radius:6px;background:#24489a;color:#fff;cursor:pointer}.why{margin-top:3px;font-size:13px;line-height:1.5;color:#3c4657}.own{font-size:11px;background:#e4ecfb;color:#24489a;border-radius:4px;padding:1px 5px;white-space:nowrap}</style></head><body>
<h1>日本株ランキング</h1><p>$now に作成・$source</p>
<div class="tabs"><button id="tab1" class="on">ランキング $($companies.Count)社</button><button id="tab2">東証の全社 $('{0:#,0}' -f $listed.Count)社</button></div><div id="v1">
"@)
if ($same) { [void]$h.Append('<p><b>前回から株価が変わっていません。市場が休みだった可能性があります。</b></p>') }
[void]$h.Append('<h2>異常な動き</h2>')
if ($odd.Count -eq 0) { [void]$h.Append('<p>基準に当てはまる会社はありませんでした。</p>') }
else {
    [void]$h.Append('<p>「理由」は報道の短いまとめです。はっきりした報道がない会社は、そう書いています。</p><div class="box"><table id="o"><tr><th class="l">会社名</th><th>株価</th><th>前日比</th><th class="l">異常な動きと理由</th></tr>')
    foreach ($r in $odd) { [void]$h.Append("<tr><td class='l'>$(Get-Link $r)</td><td class='price'>$('{0:#,0.#}' -f $r.Close)円</td><td class='$(Get-Tone $r.Change)'>$(Format-Pct $r.Change)</td><td class='l' data-c='$($r.Code)'>$(ConvertTo-Safe ($r.Flags -join '・'))</td></tr>") }
    [void]$h.Append('</table></div>')
}
[void]$h.Append("<h2>$($companies.Count)社の株価(前日比の順)</h2>")
[void]$h.Append('<p>見出しを押すと並べ替えできます。黄色は異常な動き、「保有」は保有銘柄です。会社名を押すとTradingView、「説明」を押すと何の会社かが開きます。</p><div class="box"><table id="t"><thead><tr><th>順位</th><th class="l">会社名</th><th>株価</th><th>前日比</th><th>1週間</th><th>年初来</th><th>年初来順位</th><th>出来高(倍)</th><th class="l">業種</th><th class="l">市場</th></tr></thead><tbody>')
$n = 0
foreach ($r in $byDay) {
    $n++; $cls = if ($r.Flags.Count) { ' class="odd"' } else { '' }
    [void]$h.Append("<tr$cls><td>$n</td><td class='l'>$(Get-Link $r)$($own[$r.Code])</td><td class='price'>$('{0:#,0.#}' -f $r.Close)円</td><td class='$(Get-Tone $r.Change)'>$(Format-Pct $r.Change)</td><td class='$(Get-Tone $r.Week)'>$(Format-Pct $r.Week)</td><td class='$(Get-Tone $r.Ytd)'>$(Format-Pct $r.Ytd)</td><td>$($ytdRank[$r.Code])</td><td>$('{0:0.0}' -f $r.RelVol)</td><td class='l'>$(ConvertTo-Safe $r.Group)</td><td class='l'>$($market[$r.Code])</td></tr>")
}
foreach ($m in $missing) { [void]$h.Append("<tr class='none'><td>-</td><td class='l'>$(ConvertTo-Safe $m)</td><td class='price'>データなし</td><td>-</td><td>-</td><td>-</td><td>-</td><td>-</td><td class='l'>$(ConvertTo-Safe $kind[$m])</td><td class='l'></td></tr>") }
[void]$h.Append('</tbody></table></div>')
if ($missing.Count) { [void]$h.Append("<p>データなし: $(ConvertTo-Safe ($missing -join '、'))</p>") }
[void]$h.Append("<p>異常な動きの基準: 前日比±$LIMIT_CHANGE%以上 / 出来高が10日平均の$LIMIT_VOLUME 倍以上 / ふだんの1日の値幅の$LIMIT_VOLA 倍以上。売買をすすめるものではありません。</p>")
[void]$h.Append(@'
<script>document.querySelectorAll('#t th').forEach((th,i)=>{let d=1;th.onclick=()=>{const b=document.querySelector('#t tbody');const v=r=>{const s=r.cells[i].textContent;const x=parseFloat(s.replace(/[,%+円倍]/g,''));return i==1||i>=8?s:isNaN(x)?null:x};
[...b.rows].sort((p,q)=>{const x=v(p),y=v(q);if(x===null||y===null)return (x===null)-(y===null);return (x>y?1:x<y?-1:0)*d}).forEach(r=>b.append(r));d=-d}})</script>
'@)
. (Join-Path $here 'list-view.ps1')
# 前の日の理由は使わない(株価が変わっていないときだけ残す)
$why = Join-Path $data 'reasons.csv'
if (-not $same -and -not $Demo -and (Test-Path -LiteralPath $why)) { Remove-Item -LiteralPath $why -Confirm:$false }
[IO.File]::WriteAllText((Join-Path $data 'ランキング.html'), $h.ToString(), $utf8)
$null = & (Join-Path $here 'add-reasons.ps1') -Dir $data

# ---- 要約(Claude が読んで伝える) ----
"作成: $now / 取得: $($rows.Count) 社 / データなし: $($missing -join '、')"
if ($same) { 'SAME: 前回と株価が同じ。市場が休みだった可能性。' }
"上昇 $(@($rows | Where-Object { $_.Change -gt 0 }).Count) 社 / 下落 $(@($rows | Where-Object { $_.Change -lt 0 }).Count) 社"
"ランキングの会社の異常な動き: $($odd.Count) 社"
$odd | ForEach-Object { "  $($_.Name)($($_.Code)) $(Format-Pct $_.Change) $('{0:#,0.#}' -f $_.Close)円 [$($_.Flags -join '・')]" }
if ($mkOk) {
    "全社(取引のあった $mkTotal 社)の異常な動き: $($mkOdd.Count) 社$(if ($mkPartial) { ' (一部は出ていない可能性)' })。大きい順に10社:"
    $mkOdd | Select-Object -First 10 | ForEach-Object { "  $($_.Name)($($_.Code)) $(Format-Pct $_.Change) $('{0:#,0.#}' -f $_.Close)円 [$($_.Flags -join '・')]" }
} else { "MARKET-ERROR: 全社の順位は取れませんでした。$($mkError.Substring(0, [math]::Min(200, $mkError.Length)))" }
$target = @($odd) + @($mkOdd | Select-Object -First 20) | Sort-Object Code -Unique | Sort-Object { [math]::Abs($_.Change) } -Descending
"理由を調べる会社($(@($target).Count)社): " + (($target | ForEach-Object { "$($_.Code) $($_.Name) $(Format-Pct $_.Change)" }) -join ' / ')
$known = @([IO.File]::ReadAllLines((Join-Path $data 'about.txt'), $utf8) | Where-Object { $_ -match '^[0-9A-Z]{4}\|' } | ForEach-Object { $_.Substring(0, 4) })
$noAbout = @(@($target) + @($rows) | Where-Object { $_.Code -notin $known } | Sort-Object Code -Unique)
"説明を書く会社($($noAbout.Count)社): " + (($noAbout | ForEach-Object { "$($_.Code) $($_.Name)" }) -join ' / ')
'前日比 上位5:'; $byDay | Select-Object -First 5 | ForEach-Object { "  $($_.Name)($($_.Code)) $(Format-Pct $_.Change) $('{0:#,0.#}' -f $_.Close)円" }
'前日比 下位5:'; $byDay | Select-Object -Last 5 | Sort-Object Change | ForEach-Object { "  $($_.Name)($($_.Code)) $(Format-Pct $_.Change) $('{0:#,0.#}' -f $_.Close)円" }
'年初来 上位5:'; $rows | Sort-Object { [double]$_.Ytd } -Descending | Select-Object -First 5 | ForEach-Object { "  $($_.Name)($($_.Code)) $(Format-Pct $_.Ytd) $('{0:#,0.#}' -f $_.Close)円" }
