# 見本モード用。架空の会社の、架空の株価を作る(毎回同じ値)。
$q = @'
A001,1240,8.4,250000,1.8,3.1,24.5,2.1
A002,865,-7.9,410000,5.2,-9.4,-12.0,2.4
A003,3120,0.6,120000,0.9,1.2,8.8,1.6
A004,540,1.5,900000,4.1,2.0,-3.3,1.9
A005,2015,-4.2,80000,1.1,-5.0,15.2,1.2
A006,7800,2.3,60000,1.0,4.4,41.7,2.0
A007,1505,-0.8,150000,0.8,-1.1,5.9,1.4
A008,980,0.0,30000,0.7,0.3,-6.1,1.3
A009,412,15.6,2100000,12.4,18.0,33.0,3.0
A010,2660,-11.2,700000,8.3,-13.5,-20.4,2.8
'@.Replace("`r", '').Trim().Split("`n") | ForEach-Object { , $_.Split(',') }
$utf8 = New-Object Text.UTF8Encoding($false)
$data = [ordered]@{}
foreach ($r in $q[0..7]) { $data["TSE:$($r[0])"] = [ordered]@{ close = [double]$r[1]; change = [double]$r[2]; volume = [double]$r[3]; relative_volume_10d_calc = [double]$r[4]; 'Perf.W' = [double]$r[5]; 'Perf.YTD' = [double]$r[6]; 'Volatility.M' = [double]$r[7] } }
$text = @{ data = $data } | ConvertTo-Json -Depth 5 -Compress
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'raw.jsonl'), (@{ type = 'user'; message = @{ content = @(@{ type = 'tool_result'; content = $text }) } } | ConvertTo-Json -Depth 8 -Compress), $utf8)
$lines = @(); $n = 0
foreach ($order in 'desc', 'asc') {
    $n++
    $rows = @($q | Sort-Object { [double]$_[2] } -Descending:($order -eq 'desc') | ForEach-Object { @{ symbol = "TSE:$($_[0])"; close = [double]$_[1]; change = [double]$_[2]; volume = [double]$_[3]; relative_volume_10d_calc = [double]$_[4]; 'Volatility.M' = [double]$_[7] } })
    $lines += @{ type = 'assistant'; message = @{ content = @(@{ type = 'tool_use'; id = "s$n"; input = @{ market = 'japan'; sort_by = 'change'; sort_order = $order } }) } } | ConvertTo-Json -Depth 8 -Compress
    $body = @{ data = @{ totalCount = $q.Count; rows = $rows } } | ConvertTo-Json -Depth 6 -Compress
    $lines += @{ type = 'user'; message = @{ content = @(@{ type = 'tool_result'; tool_use_id = "s$n"; content = $body }) } } | ConvertTo-Json -Depth 8 -Compress
}
[IO.File]::WriteAllLines((Join-Path $PSScriptRoot 'raw-market.jsonl'), [string[]]$lines, $utf8)