# 見本モード用。架空の会社の、架空の株価を、Claude の返事と同じ形で返す(毎回同じ値)。
# ファイルは作らず、通信もしない。
param([Parameter(Mandatory)][ValidateSet('quotes', 'market')][string]$Part, [Parameter(Mandatory)]$Calls, [Parameter(Mandatory)][string]$Tool)
$q = @'
A001,1240,8.4,250000,1.8,3.1,24.5,2.1
A002,865,-7.9,410000,5.2,-9.4,-12.0,2.4
A003,3120,0.6,120000,0.9,1.2,8.8,1.6
A004,540,1.5,900000,4.1,2.0,-3.3,1.9
A005,2015,-4.2,80000,1.1,-5.0,15.2,1.2
A006,7800,2.3,60000,1.0,4.4,41.7,2.0
A007,1505,-0.8,150000,0.8,-1.1,5.9,1.4
A008,980,0.0,0,0.0,0.3,-6.1,1.3
A009,412,15.6,2100000,12.4,18.0,33.0,3.0
A010,2660,-11.2,700000,8.3,-13.5,-20.4,2.8
'@.Replace("`r", '').Trim().Split("`n") | ForEach-Object {
    $f = $_.Split(','); $n = @($f[1..7] | ForEach-Object { [double]::Parse($_, [Globalization.CultureInfo]::InvariantCulture) })
    [pscustomobject][ordered]@{ symbol = "TSE:$($f[0])"; close = $n[0]; change = $n[1]; volume = $n[2]; relative_volume_10d_calc = $n[3]; 'Perf.W' = $n[4]; 'Perf.YTD' = $n[5]; 'Volatility.M' = $n[6] }
}
$i = 0
foreach ($call in @($Calls)) {
    $i++
    if ($Part -eq 'quotes') {
        $data = [ordered]@{}; foreach ($r in $q) { if ($call.symbols -contains $r.symbol) { $data[$r.symbol] = $r } }
    } else {
        $rows = @($q | Where-Object { $_.volume -ge 1 })
        if ($call.sort_by -eq 'change') { $rows = @($rows | Sort-Object change -Descending:($call.sort_order -eq 'desc')) }
        else { $rows = @($rows | Where-Object { $_.relative_volume_10d_calc -ge 3 -and $_.close * $_.volume -ge 10000000 } | Sort-Object relative_volume_10d_calc -Descending) }
        $data = @{ totalCount = $rows.Count; rows = $rows }
    }
    @{ type = 'assistant'; message = @{ content = @(@{ type = 'tool_use'; id = "s$i"; name = $Tool; input = $call }) } } | ConvertTo-Json -Depth 9 -Compress
    @{ type = 'user'; message = @{ content = @(@{ type = 'tool_result'; tool_use_id = "s$i"; content = (@{ data = $data } | ConvertTo-Json -Depth 6 -Compress) }) } } | ConvertTo-Json -Depth 9 -Compress
}
@{ type = 'result'; subtype = 'success'; is_error = $false } | ConvertTo-Json -Compress
