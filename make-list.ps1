# JPX 公式の「東証上場銘柄一覧」(data_j.xlsx)から、東証上場会社一覧.csv を作る。Excel は使わない。
#   使い方: powershell -ExecutionPolicy RemoteSigned -File make-list.ps1 -Xlsx data_j.xlsx のある場所
param([Parameter(Mandatory)][string]$Xlsx)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $Xlsx).ProviderPath)
try {
    function Read-Part($name) {
        $e = $zip.GetEntry($name); if (-not $e) { return $null }
        $sr = New-Object IO.StreamReader($e.Open(), [Text.Encoding]::UTF8)
        try { [xml]$sr.ReadToEnd() } finally { $sr.Dispose() }
    }
    $shared = @(); $ss = Read-Part 'xl/sharedStrings.xml'
    if ($ss) { foreach ($si in $ss.sst.si) { $shared += (@($si.SelectNodes('*[local-name()="t"]|*[local-name()="r"]/*[local-name()="t"]')) | ForEach-Object { $_.InnerText }) -join '' } }
    $sheet = Read-Part 'xl/worksheets/sheet1.xml'
} finally { $zip.Dispose() }
$head = $null; $list = @()
foreach ($row in $sheet.worksheet.sheetData.row) {
    $v = @{}
    foreach ($c in $row.c) {
        $col = $c.r -replace '\d', ''
        $v[$col] = if ($c.t -eq 's') { $shared[[int]$c.v] } elseif ($c.t -eq 'inlineStr') { $c.is.InnerText } else { [string]$c.v }
    }
    if (-not $head) { $head = @{}; foreach ($k in $v.Keys) { $head[$v[$k]] = $k }; foreach ($n in 'コード', '銘柄名', '市場・商品区分', '33業種区分') { if (-not $head[$n]) { throw "見出し「$n」が見つかりません。JPX がファイルの形を変えた可能性があります。" } }; continue }
    $market = $v[$head['市場・商品区分']]
    $code = $v[$head['コード']]
    if ($market -match 'ETF|REIT|出資証券' -or $code -notmatch '^[0-9A-Z]{4}$') { continue }   # 5けたは優先株など
    $list += [pscustomobject]@{ '証券コード' = $code; '会社名' = $v[$head['銘柄名']].Normalize('FormKC'); '市場' = ($market -replace '（.*', ''); '東証の業種' = $v[$head['33業種区分']] }
}
if ($list.Count -eq 0) { throw '会社が1社も読めませんでした。前の一覧はそのままです。' }
$list | Export-Csv -LiteralPath (Join-Path $PSScriptRoot '東証上場会社一覧.csv') -NoTypeInformation -Encoding UTF8
"$($list.Count) 社の一覧を作りました。"