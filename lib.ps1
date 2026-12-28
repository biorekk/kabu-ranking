# 共通の部品。ほかの .ps1 から読み込まれる。これだけを実行しても何も起きない。
$utf8 = New-Object Text.UTF8Encoding($false)

# ---- 判定の基準(変えるときはここ) ----
$LIMIT_CHANGE   = 7.0        # 前日比 ±7% 以上
$LIMIT_VOLUME   = 3.0        # 出来高が 10日平均の3倍以上
$LIMIT_VOLA     = 3.0        # ふだんの1日の値幅(1か月平均)の3倍以上動いた
$MIN_CHANGE_V   = 3.0        #   ただし前日比 ±3% 未満は対象外
$MIN_VALUE_YEN  = 10000000   # 出来高の判定は、売買代金(株価×出来高の概算)1000万円以上の会社だけ

# ---- 取りすぎを防ぐ上限 ----
$PER_CALL       = 45         # 1回に頼む会社の数
$MAX_COMPANIES  = 450        # 登録できる会社の数(10回分)
$TIMEOUT_SEC    = 300        # Claude を待つ時間

# ==== 値の確認 ====
function Test-Code($c) { ([string]$c) -cmatch '\A[0-9A-Z]{4}\z' }

# 数として使える値だけを返す。空・文字・true/false・NaN は $null(0 にはしない)。
function ConvertTo-Number($v) {
    if ($null -eq $v -or $v -is [string] -or $v -is [bool] -or $v -isnot [ValueType]) { return $null }
    try { $d = [double]$v } catch { return $null }
    if ([double]::IsNaN($d) -or [double]::IsInfinity($d)) { return $null }
    $d
}

# 「保有」の欄。0 や false と書いた会社を「保有」にしない。分からない書き方は $null。
function ConvertTo-Owned($v) {
    $s = ([string]$v).Normalize('FormKC').Trim().ToLowerInvariant()
    if ($s -in '', '0', 'false', 'no', 'n', 'いいえ', 'なし', '無', '-', '×') { return $false }
    if ($s -in '保有', '1', 'true', 'yes', 'y', 'はい', 'あり', '有', '○', '〇', '◯') { return $true }
    $null
}

# https の正しいURLだけを返す。それ以外は空。
function ConvertTo-SafeUrl($s) {
    $u = $null; $t = ([string]$s).Trim()
    if ($t.Length -gt 500 -or $t -match '[\s<>"''\\]' -or -not [Uri]::TryCreate($t, [UriKind]::Absolute, [ref]$u)) { return '' }
    if ($u.Scheme -cne 'https' -or $u.UserInfo -or $u.HostNameType -ne [UriHostNameType]::Dns -or $u.Host -notmatch '\.') { return '' }
    $u.AbsoluteUri
}

# ==== 画面に入れる前の変換 ====
function ConvertTo-Safe($s) { [Net.WebUtility]::HtmlEncode([string]$s) }

# <script> の中に置けるJSON。< > & / と特別な改行を、文字の番号に変える。
function ConvertTo-SafeJson($o) {
    $j = ConvertTo-Json -InputObject $o -Compress -Depth 5
    $j.Replace('<', '\u003c').Replace('>', '\u003e').Replace('&', '\u0026').Replace('/', '\u002f').Replace([string][char]0x2028, '\u2028').Replace([string][char]0x2029, '\u2029')
}
function Format-Pct($v) { if ($null -eq $v) { '-' } else { '{0:+0.0;-0.0;0.0}%' -f [double]$v } }
function Format-Yen($v) { if ($null -eq $v) { 'データなし' } else { '{0:#,0.#}円' -f [double]$v } }
function Format-Times($v) { if ($null -eq $v) { '-' } else { '{0:0.0}' -f [double]$v } }
function Get-Tone($v) { if ($null -eq $v) { '' } elseif ([double]$v -gt 0) { 'up' } elseif ([double]$v -lt 0) { 'down' } else { '' } }

# ==== 1社分のデータ ====
function Get-Flags($r) {
    $f = @()
    if ($r.State -ne '取引あり') { return , $f }
    $abs = [math]::Abs($r.Change)
    if ($abs -ge $LIMIT_CHANGE) { $f += $(if ($r.Change -gt 0) { '急騰' } else { '急落' }) }
    if ($null -ne $r.RelVol -and $null -ne $r.Volume -and $r.RelVol -ge $LIMIT_VOLUME -and $r.Close * $r.Volume -ge $MIN_VALUE_YEN) { $f += ('出来高 {0:0.0}倍' -f $r.RelVol) }
    if ($null -ne $r.Vola -and $r.Vola -gt 0 -and $abs -ge $MIN_CHANGE_V -and $abs / $r.Vola -ge $LIMIT_VOLA) { $f += ('ふだんの値幅の {0:0.0}倍' -f ($abs / $r.Vola)) }
    , $f
}

# 株価か前日比が正しくなければ $null を返す(呼ぶ側で「データなし」にする)。
# State: 取引あり / 取引なし(出来高が0)。出来高そのものが分からないときは Unknown に入れる。
function New-Row($code, $name, $group, $close, $change, $ytd, $week, $rel, $vol, $vola) {
    $close = ConvertTo-Number $close; $change = ConvertTo-Number $change
    if ($null -eq $close -or $close -le 0 -or $null -eq $change -or $change -le -100) { return $null }
    $rel = ConvertTo-Number $rel; $vol = ConvertTo-Number $vol; $vola = ConvertTo-Number $vola
    if ($null -ne $rel -and $rel -lt 0) { $rel = $null }
    if ($null -ne $vol -and $vol -lt 0) { $vol = $null }
    if ($null -ne $vola -and $vola -lt 0) { $vola = $null }
    $unknown = @(); if ($null -eq $vol -or ($null -eq $rel -and $vol -ne 0)) { $unknown += '出来高' }; if ($null -eq $vola) { $unknown += '値幅' }
    $r = [pscustomobject]@{ Code = $code; Name = $name; Group = $group; Close = $close; Change = $change
        Ytd = (ConvertTo-Number $ytd); Week = (ConvertTo-Number $week); RelVol = $rel; Volume = $vol; Vola = $vola
        State = $(if ($null -ne $vol -and $vol -eq 0) { '取引なし' } else { '取引あり' }); Unknown = $unknown; Flags = @() }
    $r.Flags = Get-Flags $r
    $r
}

# ==== 登録した会社の一覧 ====
function Get-NameKey($s) { (([string]$s).Normalize('FormKC') -replace '株式会社|\(株\)|ホールディングス|HD\b|グループ|[\s・･.,&\u0027\u2019\-‐－ー]', '').ToLowerInvariant() }

function Read-Companies($file, $names) {
    $list = @(); $warn = @(); $seen = @{}
    $rows = @(Import-Csv -LiteralPath $file -Encoding UTF8)
    if (-not $rows.Count) { throw 'companies.csv に会社がありません。' }
    foreach ($n in '証券コード', '会社名', '業種', '保有') { if ($rows[0].PSObject.Properties.Name -notcontains $n) { throw "companies.csv に見出し「$n」がありません。" } }
    foreach ($c in $rows) {
        $code = ([string]$c.'証券コード').Trim(); $name = ([string]$c.'会社名').Trim()
        if (-not (Test-Code $code)) { $warn += "証券コードの形が正しくない行をとばしました: $name"; continue }
        if ($seen[$code]) { $warn += "$code が2回以上あります。はじめの行だけを使います"; continue }
        $seen[$code] = $true
        if (-not $name) { $name = if ($names[$code]) { $names[$code].'会社名' } else { $code } }
        if (-not $names[$code]) { $warn += "$code $name は、東証の一覧にありません" }
        else {
            $a = Get-NameKey $name; $b = Get-NameKey $names[$code].'会社名'
            if (-not $a -or -not $b -or -not ($a.Contains($b) -or $b.Contains($a))) { $warn += "$code の会社名「$name」が、東証の一覧「$($names[$code].'会社名')」とちがいます" }
        }
        $own = ConvertTo-Owned $c.'保有'
        if ($null -eq $own) { $warn += "$code の「保有」の書き方が分からないので、保有なしにしました"; $own = $false }
        $list += [pscustomobject]@{ Code = $code; Name = $name; Group = ([string]$c.'業種').Trim(); Own = $own }
    }
    if (-not $list.Count) { throw 'companies.csv に使える会社がありません。' }
    if ($list.Count -gt $MAX_COMPANIES) { throw "登録できるのは $MAX_COMPANIES 社までです(いまは $($list.Count) 社)。" }
    [pscustomobject]@{ List = $list; Warn = $warn }
}

# ==== 取引日の目安(カレンダーからの推定。データからは取引日が分からないため) ====
function Get-Holidays([int]$y) {
    $d = @(); foreach ($p in '1-1', '2-11', '2-23', '4-29', '5-3', '5-4', '5-5', '8-11', '11-3', '11-23') { $m, $n = $p.Split('-'); $d += [datetime]::new($y, $m, $n) }
    foreach ($p in @(1, 2), @(7, 3), @(9, 3), @(10, 2)) { $f = [datetime]::new($y, $p[0], 1); $d += $f.AddDays((8 - [int]$f.DayOfWeek) % 7 + 7 * ($p[1] - 1)) }
    $k = $y - 1980; $leap = [math]::Floor($k / 4)
    $d += [datetime]::new($y, 3, [int][math]::Floor(20.8431 + 0.242194 * $k - $leap)); $d += [datetime]::new($y, 9, [int][math]::Floor(23.2488 + 0.242194 * $k - $leap))
    foreach ($x in @($d)) { if ($x.DayOfWeek -eq 'Sunday') { $z = $x.AddDays(1); while ($d -contains $z) { $z = $z.AddDays(1) }; $d += $z } }
    foreach ($x in @($d)) { if ($d -contains $x.AddDays(2) -and $d -notcontains $x.AddDays(1)) { $d += $x.AddDays(1) } }
    foreach ($p in @(1, 2), @(1, 3), @(12, 31)) { $d += [datetime]::new($y, $p[0], $p[1]) }   # 年末年始の休み
    $d
}
function Test-TradingDay([datetime]$d) { $d.DayOfWeek -notin 'Saturday', 'Sunday' -and (Get-Holidays $d.Year) -notcontains $d.Date }
# $now は日本時間。いちばん新しい取引日と、いまが取引時間中かどうかを返す。
function Get-Session([datetime]$now) {
    $today = Test-TradingDay $now; $d = $now.Date
    if (-not $today -or $now.TimeOfDay -lt [timespan]'09:00') { do { $d = $d.AddDays(-1) } until (Test-TradingDay $d) }
    [pscustomobject]@{ Day = $d; TodayIsTradingDay = $today; Open = ($today -and $now.TimeOfDay -ge [timespan]'09:00' -and $now.TimeOfDay -lt [timespan]'15:30') }
}

# ==== TradingView の公式MCPに頼む内容 ====
$TOOL_QUOTES = 'mcp__tradingview__mcp-tv-get-symbol-data-batch'
$TOOL_MARKET = 'mcp__tradingview__mcp-tv-run-screener'
function Get-QuoteCalls($codes) {
    foreach ($c in $codes) { if (-not (Test-Code $c)) { throw '証券コードの形が正しくありません。' } }
    $codes = @($codes)
    for ($i = 0; $i -lt $codes.Count; $i += $PER_CALL) {
        [ordered]@{ symbols = @($codes[$i..([math]::Min($i + $PER_CALL, $codes.Count) - 1)] | ForEach-Object { "TSE:$_" })
            columns = @('name', 'close', 'change', 'volume', 'relative_volume_10d_calc', 'Perf.W', 'Perf.YTD', 'Volatility.M') }
    }
}
# 値上がり上位100・値下がり上位100・出来高急増(最大200)だけ。全社の株価は取らない。
function Get-MarketCalls {
    $cols = @('name', 'close', 'change', 'volume', 'relative_volume_10d_calc', 'Volatility.M')
    foreach ($order in 'desc', 'asc') {
        [ordered]@{ market = 'japan'; filters = [ordered]@{ exchange = @('TSE'); type = 'stock'; is_primary = $true; volume = @(1, $null) }; sort_by = 'change'; sort_order = $order; limit = 100; columns = $cols }
    }
    [ordered]@{ market = 'japan'; filters = [ordered]@{ exchange = @('TSE'); type = 'stock'; is_primary = $true; relative_volume_10d_calc = @($LIMIT_VOLUME, $null); 'Value.Traded' = @($MIN_VALUE_YEN, $null) }
        sort_by = 'relative_volume_10d_calc'; sort_order = 'desc'; limit = 200; columns = $cols }
}

# 頼んだ内容と、実際に使われた内容を比べるための、順番によらない文字列
function Get-Canon($o) {
    if ($null -eq $o) { return 'null' }
    if ($o -is [string]) { return '"' + $o + '"' }
    if ($o -is [bool]) { return ([string]$o).ToLowerInvariant() }
    if ($o -is [ValueType]) { return ([double]$o).ToString('R', [Globalization.CultureInfo]::InvariantCulture) }
    if ($o -is [Collections.IDictionary]) { return '{' + ((@($o.Keys) | Sort-Object | ForEach-Object { "$($_):" + (Get-Canon $o[$_]) }) -join ',') + '}' }
    if ($o -is [Collections.IEnumerable]) {
        $p = @($o | ForEach-Object { Get-Canon $_ }); if (-not @($o | Where-Object { $_ -isnot [string] }).Count) { $p = @($p | Sort-Object) }
        return '[' + ($p -join ',') + ']'
    }
    '{' + ((@($o.PSObject.Properties) | Sort-Object Name | ForEach-Object { "$($_.Name):" + (Get-Canon $_.Value) }) -join ',') + '}'
}

# Claude の出力(1行に1つのJSON)を読み、頼んだとおりの呼び出しだけだったかを確かめる。
# 返す値: 頼んだ順に { Input; Data; Error }。予定外の呼び出しがあれば止める。
function Read-Stream($lines, $tool, $calls) {
    $calls = @($calls); $want = @{}
    $out = @(foreach ($c in $calls) { [pscustomobject]@{ Input = $c; Data = $null; Error = '呼び出されませんでした' } })
    for ($i = 0; $i -lt $calls.Count; $i++) { $want[(Get-Canon $calls[$i])] = $i }
    $ids = @{}; $used = @{}; $skip = @{}; $end = $null
    foreach ($line in $lines) {
        if (-not ([string]$line).Trim()) { continue }
        try { $o = $line | ConvertFrom-Json } catch { throw 'Claude の返事を読み取れませんでした(JSONの形がこわれています)。' }
        if ($o.type -eq 'result') { $end = $o; continue }
        if ($o.type -notin 'assistant', 'user') { continue }
        foreach ($c in @($o.message.content)) {
            if ($c.type -eq 'tool_use') {
                if ($c.name -ceq 'ToolSearch') { $skip[[string]$c.id] = $true; continue }   # 道具の一覧を探すだけ。株価は取らない
                if ($c.name -cne $tool) { throw "予定していない機能が使われました: $($c.name)" }
                # 数や一覧が文字として渡されることがあるので、元の形に戻してから比べる
                $in = @{}
                foreach ($p in @($c.input.PSObject.Properties)) {
                    $v = $p.Value
                    if ($v -is [string] -and $calls.Count -and $null -ne $calls[0][$p.Name] -and $calls[0][$p.Name] -isnot [string]) { try { $v = $v | ConvertFrom-Json } catch { } }
                    $in[$p.Name] = $v
                }
                $key = Get-Canon $in
                if (-not $want.ContainsKey($key)) { throw '頼んだ内容とちがう呼び出しがありました。' }
                if ($used[$key]) { throw '同じ呼び出しが2回以上ありました。' }
                $used[$key] = $true; $ids[[string]$c.id] = $want[$key]
            } elseif ($c.type -eq 'tool_result') {
                if ($skip.ContainsKey([string]$c.tool_use_id)) { continue }
                if (-not $ids.ContainsKey([string]$c.tool_use_id)) { throw '頼んでいない結果が届きました。' }
                $t = $out[$ids[[string]$c.tool_use_id]]
                $text = if ($c.content -is [string]) { $c.content } else { (@($c.content) | Where-Object { $_.type -eq 'text' } | ForEach-Object { $_.text }) -join '' }
                if ($c.is_error) { $t.Error = 'TradingView からエラーが返りました'; continue }
                try { $d = $text | ConvertFrom-Json } catch { $d = $null }
                if ($null -eq $d -or $null -eq $d.data) { $t.Error = 'TradingView の返事が予定の形ではありません'; continue }
                $t.Data = $d.data; $t.Error = ''
            }
        }
    }
    if ($null -eq $end) { throw 'Claude の返事が途中で終わっています。' }
    if ($end.is_error -or $end.subtype -ne 'success') { throw "Claude がエラーで終わりました($($end.subtype))。" }
    , $out
}

# Claude を1回だけ動かす。株価はファイルに書かず、メモリの中だけで受け取る。
#   --no-session-persistence : Claude Code の会話の記録に残さない
#   --tools ToolSearch と --allowedTools : 使えるのは、読み取り専用の1機能と、それを読み込む ToolSearch だけ
function Invoke-Claude($prompt, $tool) {
    $cmd = Get-Command claude -CommandType Application -ErrorAction SilentlyContinue | Where-Object { $_.Source -match '\.(exe|cmd)$' } | Select-Object -First 1
    if (-not $cmd) { throw 'Claude Code(claude)が見つかりません。' }
    $opt = "-p --model haiku --output-format stream-json --verbose --no-session-persistence --tools ToolSearch --allowedTools $tool"
    $si = New-Object Diagnostics.ProcessStartInfo
    if ($cmd.Source -match '\.exe$') { $si.FileName = $cmd.Source; $si.Arguments = $opt } else { $si.FileName = $env:ComSpec; $si.Arguments = "/d /s /c `"`"$($cmd.Source)`" $opt`"" }
    $si.UseShellExecute = $false; $si.CreateNoWindow = $true
    $si.RedirectStandardInput = $true; $si.RedirectStandardOutput = $true; $si.RedirectStandardError = $true
    $si.StandardOutputEncoding = $utf8; $si.StandardErrorEncoding = $utf8
    $p = [Diagnostics.Process]::Start($si)
    try {
        $so = $p.StandardOutput.ReadToEndAsync(); $null = $p.StandardError.ReadToEndAsync()
        $b = $utf8.GetBytes($prompt)
        try { $p.StandardInput.BaseStream.Write($b, 0, $b.Length); $p.StandardInput.Close() } catch { }   # 先に終わったときは、下の終了コードで分かる
        if (-not $p.WaitForExit($TIMEOUT_SEC * 1000)) { $null = & taskkill.exe /T /F /PID $p.Id; throw "Claude が $TIMEOUT_SEC 秒たっても終わらないので止めました。" }
        $p.WaitForExit()
        if ($p.ExitCode -ne 0) { throw "Claude が失敗しました(終了コード $($p.ExitCode))。" }
        , @($so.Result -split "`r?`n")
    } finally { $p.Dispose() }
}
function Invoke-TradingView($tool, $calls) {
    $calls = @($calls); $n = 0
    $body = $calls | ForEach-Object { $n++; "Call ${n}: " + (ConvertTo-Json -InputObject $_ -Compress -Depth 5) }
    $prompt = "Call the tool $tool exactly $($calls.Count) time(s) with exactly these arguments, then reply only: done`n" +
        "If the tool is not loaded yet, first load it with ToolSearch (query: select:$tool).`n" +
        "Do not retry a failed call. Do not call anything else. Never change the arguments.`n" + ($body -join "`n")
    Read-Stream (Invoke-Claude $prompt $tool) $tool $calls
}

# ==== 画面のファイル ====
# 別名で書いて確かめてから置きかえる。途中で失敗しても、前の画面はこわれない。
function Save-Page($file, $html) {
    foreach ($m in '<!--FAIL-->', '/*R*/', '/*B*/', '/*W*/', '</html>') { if ($html.IndexOf($m) -lt 0) { throw "画面の形が正しくありません($m がない)。" } }
    Write-Whole $file $html
}
function Write-Whole($file, $html) {
    $tmp = "$file.tmp"
    try {
        [IO.File]::WriteAllText($tmp, $html, $utf8)
        if ([IO.File]::ReadAllText($tmp, $utf8) -cne $html) { throw '画面を正しく書けませんでした。' }
        if (Test-Path -LiteralPath $file) { [IO.File]::Replace($tmp, $file, [NullString]::Value) } else { [IO.File]::Move($tmp, $file) }
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -Confirm:$false } }
}

# 更新に失敗したとき、前の画面のいちばん上に「古い」と書く。
function Set-FailNote($file, $when) {
    if (-not (Test-Path -LiteralPath $file)) { return }
    $html = [IO.File]::ReadAllText($file, $utf8)
    $note = "<!--FAIL--><p class=`"warn`" style=`"background:#fde8e6;border:1px solid #c22f2f;color:#8f1d1d;padding:10px 14px;border-radius:6px`"><b>$(ConvertTo-Safe $when) の更新に失敗しました。</b>下の内容は、その前に作った古いものです。</p><!--/FAIL-->"
    $a = $html.IndexOf('<!--FAIL-->'); $b = $html.IndexOf('<!--/FAIL-->')
    if ($a -ge 0 -and $b -gt $a) { $html = $html.Substring(0, $a) + $note + $html.Substring($b + 12) }
    else { $a = $html.IndexOf('<h1>'); if ($a -lt 0) { return }; $html = $html.Substring(0, $a) + $note + $html.Substring($a) }
    Write-Whole $file $html
}

# 前の版や、途中で止められたときに残ったファイルを消す(自分が作る名前のものだけ)。
function Clear-Leftover($dir) {
    foreach ($n in 'raw.jsonl', 'raw-market.jsonl', 'last-mark.txt', 'ランキング.html.tmp') {
        $f = Join-Path $dir $n; if (Test-Path -LiteralPath $f -PathType Leaf) { Remove-Item -LiteralPath $f -Force -Confirm:$false; "残っていたファイルを消しました: $n" }
    }
}

# ==== 理由と会社の説明 ====
function Set-Block($text, $tag, $map) {
    $a = $text.IndexOf($tag); $b = if ($a -ge 0) { $text.IndexOf($tag, $a + 5) } else { -1 }
    if ($b -lt 0) { throw "ランキング.html に $tag の場所がありません。" }
    $text.Substring(0, $a + 5) + (ConvertTo-SafeJson $map) + $text.Substring($b)
}

# reasons.csv(コード,理由,出典,日付)。出典と日付の両方が正しいものだけ「確認ずみ」にする。
function Read-Reasons($file) {
    $map = [ordered]@{}; $bad = @()
    if (Test-Path -LiteralPath $file) {
        foreach ($r in @(Import-Csv -LiteralPath $file -Encoding UTF8)) {
            $code = ([string]$r.'コード').Trim(); $text = ([string]$r.'理由').Trim(); $url = ConvertTo-SafeUrl $r.'出典'; $day = ([string]$r.'日付').Trim(); $d = [datetime]::MinValue
            if (-not (Test-Code $code) -or -not $text -or $text.Length -gt 80 -or ($r.'出典' -and -not $url)) { $bad += "理由 $code"; continue }
            if (-not [datetime]::TryParseExact($day, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { $day = '' }
            $map[$code] = @($text, $url, $day)
        }
    }
    [pscustomobject]@{ Map = $map; Bad = $bad }
}

# about.txt と about-wiki.txt。Wikipedia の分は、東証の会社名と記事が合うものだけを使う。
function Test-WikiMatch($name, $title, $text) {
    $plain = ($title -replace '\s*[\(（].*$', '').Normalize('FormKC'); $same = $plain -ceq ([string]$name).Normalize('FormKC')
    $n = Get-NameKey $name; $t = Get-NameKey $plain
    if (-not $same -and ($n.Length -lt 2 -or -not $t)) { return $false }
    if ($text -notmatch '会社|企業|メーカー|銀行|証券|保険|法人|事業|チェーン|グループ|商社|ベンチャー') { return $false }
    if ($same -or $n -ceq $t) { return $true }
    (Get-NameKey $text).Contains($n)
}
function Read-About($dir, $names) {
    $about = [ordered]@{}; $wiki = [ordered]@{}; $bad = @(); $hidden = 0
    $f1 = Join-Path $dir 'about.txt'; $f2 = Join-Path $dir 'about-wiki.txt'
    if (Test-Path -LiteralPath $f1) {
        foreach ($line in [IO.File]::ReadAllLines($f1, $utf8)) {
            if (-not $line.Trim() -or $line.StartsWith('#')) { continue }
            $f = @($line.Split('|') | ForEach-Object { $_.Trim() })
            if ($f.Count -ne 4 -or -not (Test-Code $f[0]) -or ($f -contains '')) { $bad += '説明 ' + $line.Substring(0, [math]::Min(20, $line.Length)); continue }
            $about[$f[0]] = @($f[1], $f[2], $f[3])
        }
    }
    if (Test-Path -LiteralPath $f2) {
        foreach ($line in [IO.File]::ReadAllLines($f2, $utf8)) {
            $f = @($line.Split("`t"))
            if ($line.StartsWith('#') -or $f.Count -ne 3 -or -not (Test-Code $f[0]) -or -not $f[2] -or $about.Contains($f[0])) { continue }
            if ($names[$f[0]] -and (Test-WikiMatch $names[$f[0]].'会社名' $f[1] $f[2])) { $wiki[$f[0]] = @($f[1], $f[2]) } else { $hidden++ }
        }
    }
    [pscustomobject]@{ About = $about; Wiki = $wiki; Bad = $bad; Hidden = $hidden }
}
function Read-Listed($dir) {
    $names = @{}; $list = @()
    foreach ($c in @(Import-Csv -LiteralPath (Join-Path $dir '東証上場会社一覧.csv') -Encoding UTF8)) {
        if ((Test-Code $c.'証券コード') -and -not $names[$c.'証券コード']) { $names[$c.'証券コード'] = $c; $list += $c }
    }
    if (-not $list.Count) { throw '東証上場会社一覧.csv に使える会社がありません。' }
    [pscustomobject]@{ Names = $names; List = $list }
}
function Add-Extras($html, $dir, $names) {
    $r = Read-Reasons (Join-Path $dir 'reasons.csv'); $a = Read-About $dir $names
    $html = Set-Block $html '/*R*/' $r.Map
    $html = Set-Block $html '/*B*/' $a.About
    $html = Set-Block $html '/*W*/' $a.Wiki
    $log = @("理由: $($r.Map.Count) 社 / 説明: $($a.About.Count) 社 / Wikipedia の紹介: $($a.Wiki.Count) 社(会社名と合うか確かめられず、出していないもの $($a.Hidden) 社)")
    $bad = @($r.Bad) + @($a.Bad); if ($bad.Count) { $log += "形が合わず入れなかった行: $($bad -join ' / ')" }
    [pscustomobject]@{ Html = $html; Log = $log }
}
