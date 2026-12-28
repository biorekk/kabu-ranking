# make-ranking.ps1 から読み込まれる。ランキング.html の2枚目「東証の全社」を $h に書き足す。
# 会社の一覧は、make-list.ps1 で JPX 公式のファイルから作る。
# 株価は、登録した会社と、全社の値上がり上位・値下がり上位・出来高急増の会社だけに付く。ほかの会社の値は取っていない。

# ---- 全社の上位・下位・出来高急増 ----
$mk = @{}; $mkRank = @{}; $mkCount = @{}; $mkTotal = @{}; $mkErrors = @(); $mkPartial = $false
try {
    if ($Demo) {
        $calls = @(Get-MarketCalls)
        $gotM = Read-Stream (& (Join-Path $data 'make-sample.ps1') market $calls $TOOL_MARKET) $TOOL_MARKET $calls
    } else { $gotM = & (Join-Path $here 'fetch-market.ps1') }
    foreach ($g in @($gotM)) {
        $part = if ($g.Input.sort_by -ne 'change') { '出来高急増' } elseif ($g.Input.sort_order -eq 'desc') { '値上がり上位' } else { '値下がり上位' }
        if ($g.Error) { $mkErrors += "$part($($g.Error))"; continue }
        $list = @($g.Data.rows | Where-Object { $null -ne $_ }); $total = ConvertTo-Number $g.Data.totalCount
        if ($null -eq $total -or $total -lt $list.Count -or $list.Count -gt $g.Input.limit) { $mkErrors += "$part(件数が合わない)"; continue }
        $mkCount[$part] = $list.Count; $mkTotal[$part] = [int]$total
        # 頼んだ順に並んでいないときは、順位を付けない
        $ordered = $part -ne '出来高急増'; $before = $null
        if ($ordered) {
            foreach ($q in $list) {
                $v = ConvertTo-Number $q.change
                if ($null -eq $v -or ($null -ne $before -and (($part -eq '値上がり上位' -and $v -gt $before) -or ($part -eq '値下がり上位' -and $v -lt $before)))) { $mkErrors += "$part(並び順がおかしいので順位なし)"; $ordered = $false; break }
                $before = $v
            }
        }
        if ($list.Count -lt $total -and ($part -eq '出来高急増' -or -not $ordered -or [math]::Abs($before) -ge $LIMIT_CHANGE)) { $mkPartial = $true }
        $i = 0
        foreach ($q in $list) {
            $i++; $code = ([string]$q.symbol) -replace '\ATSE:', ''
            if (-not (Test-Code $code) -or -not $names[$code]) { continue }
            if (-not $mk[$code]) {
                $r = New-Row $code $names[$code].'会社名' '' $q.close $q.change $null $null $q.relative_volume_10d_calc $q.volume $q.'Volatility.M'
                if ($null -eq $r) { continue }
                $mk[$code] = $r
            }
            if ($ordered) { $mkRank[$code] = $(if ($part -eq '値上がり上位') { $i } else { [int]$total - $i + 1 }) }
        }
    }
} catch { $mkErrors += $_.Exception.Message; $mk = @{}; $mkRank = @{}; $mkCount = @{}; $mkTotal = @{} }
$time2 = [datetime]::UtcNow.AddHours(9).ToString('HH:mm')
$mkOdd = @($mk.Values | Where-Object { $_.Flags.Count -gt 0 } | Sort-Object { [math]::Abs($_.Change) } -Descending)

# ---- 画面 ----
$rowOf = @{}; foreach ($k in $mk.Keys) { $rowOf[$k] = $mk[$k] }; $rows | ForEach-Object { $rowOf[$_.Code] = $_ }
$mineOf = @{}; $companies | ForEach-Object { $mineOf[$_.Code] = $(if ($_.Own) { 2 } else { 1 }) }
$lost = @{}; $missing | ForEach-Object { $lost[$_.Code] = $true }
$json = New-Object Text.StringBuilder
foreach ($c in $listed) {
    $code = $c.'証券コード'; $r = $rowOf[$code]; $price = ''; $chg = ''; $rel = ''; $flag = ''; $sortKey = $null
    if ($r) {
        $price = Format-Yen $r.Close; $chg = Format-Pct $r.Change; $flag = $r.Flags -join '・'; $sortKey = $r.Change
        $rel = if ($r.State -eq '取引なし') { '取引なし' } else { Format-Times $r.RelVol }
    } elseif ($lost[$code]) { $price = 'データなし' }
    if ($json.Length) { [void]$json.Append(",`n") }
    [void]$json.Append((ConvertTo-SafeJson @($code, [string]$c.'会社名', [string]$c.'市場', [string]$c.'東証の業種', $price, $chg, $rel, $flag, [int]$mineOf[$code], [int]$mkRank[$code], $sortKey)))
}
$parts = @(foreach ($k in '値上がり上位', '値下がり上位', '出来高急増') { if ($mkCount.ContainsKey($k)) { "$k$($mkCount[$k])社" } })
$note = "株価が出るのは、登録した会社$(if ($parts.Count) { 'と、' + ($parts -join '・') })だけです($time2 ごろに取得)。空らんの会社は、株価を取りに行っていません(動いていないという意味ではありません)。"
$base = @(@($mkTotal['値上がり上位'], $mkTotal['値下がり上位']) | Where-Object { $_ } | Sort-Object -Unique)
if ($mkRank.Count) { $note += "順位は、取引のあった$(($base | ForEach-Object { '{0:#,0}' -f $_ }) -join '〜')社の中の前日比の順位です。" }
if ($lost.Count) { $note += '「データなし」は、取ろうとして取れなかった会社です。' }
$note += "登録した会社の株価は $time1 の値なので、全社の順位と少しずれることがあります。上位・下位に入らない「ふだん静かな株」の動きは、見つけられません。"
if ($mkPartial) { $note += '<b>異常な動きの会社が多く、一部は出ていません。</b>' }
if ($mkErrors.Count) { $note = "<b>今回は一部を取れませんでした: $(ConvertTo-Safe ($mkErrors -join '、'))。</b>" + $note }
[void]$h.Append(@"
</div><div id="v2" hidden><style>#a th,#a td{white-space:nowrap}#a td:nth-child(3),#a td:nth-child(9){white-space:normal}#a td:nth-child(9){min-width:210px}#a tr.odd td{background:#fff6dc}@media(max-width:760px){#a th:nth-child(4),#a td:nth-child(4),#a th:nth-child(5),#a td:nth-child(5),#a th:nth-child(8),#a td:nth-child(8){display:none}}</style>
<div class="bar"><input type="search" id="q" placeholder="会社名・証券コードで検索" aria-label="検索"><select id="m" aria-label="市場"><option value="">すべての市場</option></select><select id="k" aria-label="業種"><option value="">すべての業種</option></select><label><input type="checkbox" id="x"> 異常な動きだけ</label><label><input type="checkbox" id="w"> 登録した会社だけ</label></div>
<p id="n" aria-live="polite"></p><p>$note 黄色は異常な動きです。会社名を押すとTradingView、「説明」を押すと何の会社かが開きます。</p>
<div class="box"><table id="a"><thead><tr><th>順位</th><th class="l">コード</th><th class="l">会社名</th><th class="l">市場</th><th class="l">東証の業種</th><th>株価</th><th>前日比</th><th>出来高(倍)</th><th class="l">異常な動きと理由</th></tr></thead><tbody></tbody></table></div>
<p>$(if ($Demo) { '会社の一覧も架空です。' } else { '会社の一覧の出典: 日本取引所グループ「東証上場銘柄一覧」(ETF・REITなどは除く)' })</p></div>
<script nonce="$nonce">const R=/*R*/{}/*R*/;
const D=[
"@)
[void]$h.Append($json.ToString())
[void]$h.Append(@'
];
const B=/*B*/{}/*B*/;
const W=/*W*/{}/*W*/;
const M=new Map(D.map(r=>[r[0],r]));
function el(t,c,x){const e=document.createElement(t);if(c)e.className=c;if(x)e.textContent=x;return e}
function web(s){try{const u=new URL(s);return u.protocol==="https:"?u.href:""}catch(e){return ""}}
function link(x,u){const a=el("a","",x);a.href=web(u);a.target="_blank";a.rel="noopener noreferrer";return a}
function why(d,c){const x=R[c];if(!x)return;const u=web(x[1]),p=el("div","why",(u&&x[2]?"理由: ":"未確認: ")+x[0]+(x[2]?" ("+x[2]+")":""));if(u)p.append(" ",link("出典",u));d.append(p)}
document.querySelectorAll("#o td[data-c]").forEach(d=>why(d,d.dataset.c));
const box=el("dialog");box.id="info";document.body.append(box);box.onclick=e=>{if(e.target===box)box.close()};
function info(c){const r=M.get(c),b=B[c];box.replaceChildren();const h=el("h2","",(r?r[1]:"")+" ("+c+")");h.id="infoT";box.setAttribute("aria-labelledby","infoT");box.append(h);
if(r)box.append(el("p","sub",r[2]+"・"+r[3]));
if(b){box.append(el("p","lead",b[0]),el("h3","","主な仕事・商品"));const u=el("ul");b[1].split("／").forEach(x=>u.append(el("li","",x)));box.append(u,el("h3","","もうけ方と特徴"),el("p","",b[2]))}
else if(W[c]){const w=W[c],q=el("p","sub","出典: Wikipedia ");q.append(link("「"+w[0]+"」","https://ja.wikipedia.org/wiki/"+encodeURIComponent(w[0])),"(",link("CC BY-SA 4.0","https://creativecommons.org/licenses/by-sa/4.0/deed.ja"),"、冒頭の一部を省略)");box.append(el("p","",w[1]),q,el("p","sub","会社名と記事が合うかを、機械で確かめただけです。内容がちがうことがあります。"))}
else box.append(el("p","","この会社の説明は、まだないか、正しいか確かめられないので出していません。下のリンクで会社の情報を見られます。"));
const p=el("p");p.append(link("会社の情報(Yahoo!ファイナンス)","https://finance.yahoo.co.jp/quote/"+encodeURIComponent(c)+".T/profile"),link("TradingView","https://jp.tradingview.com/symbols/TSE-"+encodeURIComponent(c)+"/"));box.append(p);
const k=el("button","","閉じる");k.onclick=()=>box.close();box.append(k);box.showModal();box.scrollTop=0}
function btn(c){const b=el("button","more","説明");b.type="button";b.setAttribute("aria-label",(M.has(c)?M.get(c)[1]:c)+"の説明");b.onclick=()=>info(c);return b}
document.querySelectorAll("#o td:first-child a,#t td:nth-child(2) a").forEach(a=>{const c=a.href.match(/TSE-([0-9A-Z]{4})/)[1];a.parentElement.append(" ",btn(c))});
{const $=i=>document.getElementById(i),N=s=>s.normalize('NFKC').toLowerCase().replace(/[\s・]/g,'').replace(/[ぁ-ゖ]/g,c=>String.fromCharCode(c.charCodeAt(0)+96));
let rows=null;const body=document.querySelector('#a tbody');
const f=()=>{const q=N($('q').value),m=$('m').value,k=$('k').value,w=$('w').checked,o=$('x').checked;let n=0;
rows.forEach(x=>{const ok=(!q||x.s.includes(q))&&(!m||x.r[2]==m)&&(!k||x.r[3]==k)&&(!w||x.r[8]>0)&&(!o||!!x.r[7]);x.t.hidden=!ok;if(ok)n++});$('n').textContent=`${n.toLocaleString()}社を表示中`};
const num=s=>{const x=parseFloat((s||'').replace(/[,%+円]/g,''));return isNaN(x)?null:x};
const key=[r=>r[9]||null,r=>r[0],r=>r[1],r=>r[2],r=>r[3],r=>num(r[4]),r=>r[10],r=>num(r[6]),r=>r[7]||null];
const sort=(i,d)=>{rows.sort((p,q)=>{const x=key[i](p.r),y=key[i](q.r);if(x===null||y===null)return (x===null)-(y===null)||(p.r[0]<q.r[0]?-1:1);return (typeof x=='string'?x.localeCompare(y,'ja'):x-y)*d});body.append(...rows.map(x=>x.t))};
const init=()=>{[['m',2],['k',3]].forEach(([id,i])=>{const c=new Map();D.forEach(r=>c.set(r[i],(c.get(r[i])||0)+1));c.forEach((n,v)=>$(id).add(new Option(`${v} (${n})`,v)))});
rows=D.map(r=>{const t=document.createElement('tr');if(r[7])t.className='odd';const tone=r[5][0]=='+'?'up':r[5][0]=='-'?'down':'';
[[r[9]?r[9].toLocaleString():'',''],[r[0],'l'],[r[1],'l'],[r[2],'l'],[r[3],'l'],[r[4],'price'],[r[5],tone],[r[6],''],[r[7],'l']].forEach(([v,c],i)=>{const d=document.createElement('td');if(i==2)d.append(link(v,'https://jp.tradingview.com/symbols/TSE-'+encodeURIComponent(r[0])+'/'));else d.textContent=v;d.className=c;
if(i==8&&v)why(d,r[0]);if(i==2&&r[8])d.append(' ',el('span','own',r[8]==2?'保有':'登録'));if(i==2)d.append(' ',btn(r[0]));t.append(d)});return {r,t,s:N(r[0]+' '+r[1])}});
sort(6,-1);['q','m','k','w','x'].forEach(i=>$(i).addEventListener('input',f));
document.querySelectorAll('#a th').forEach((h,i)=>{let d=i>=5&&i<=7?-1:1;h.onclick=()=>{sort(i,d);d=-d}});f()};
const show=n=>{if(n==2&&!rows)init();[1,2].forEach(i=>{$('v'+i).hidden=i!=n;$('tab'+i).classList.toggle('on',i==n)})};$('tab1').onclick=()=>show(1);$('tab2').onclick=()=>show(2)}
</script></body></html>
'@)
