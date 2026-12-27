# ランキング.html に、reasons.csv の「理由」と about.txt の「会社の説明」を入れる。株価は取らない。
param([string]$Dir = $PSScriptRoot)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$utf8 = New-Object Text.UTF8Encoding($false)
$page = Join-Path $Dir 'ランキング.html'
$html = [IO.File]::ReadAllText($page, $utf8); $bad = @()
function Set-Block($text, $tag, $map) {
    $a = $text.IndexOf($tag); $b = if ($a -ge 0) { $text.IndexOf($tag, $a + 5) } else { -1 }
    if ($b -lt 0) { throw "ランキング.html に $tag の場所がありません。" }
    $text.Substring(0, $a + 5) + (ConvertTo-Json -InputObject $map -Compress -Depth 4) + $text.Substring($b)
}
$csv = Join-Path $Dir 'reasons.csv'
if (Test-Path -LiteralPath $csv) {
    $map = [ordered]@{}
    foreach ($r in @(Import-Csv -LiteralPath $csv -Encoding UTF8)) {
        $code = ([string]$r.'コード').Trim(); $text = ([string]$r.'理由').Trim(); $url = ([string]$r.'出典').Trim()
        if ($code -notmatch '^[0-9A-Z]{4}$' -or -not $text -or $text.Length -gt 80 -or ($url -and $url -notmatch '^https://')) { $bad += "$code $text"; continue }
        $map[$code] = @($text, $url)
    }
    $html = Set-Block $html '/*R*/' $map
    "理由を入れた会社: $($map.Count) 社"
}
$about = [ordered]@{}
foreach ($line in [IO.File]::ReadAllLines((Join-Path $Dir 'about.txt'), $utf8)) {
    if (-not $line.Trim() -or $line.StartsWith('#')) { continue }
    $f = @($line.Split('|') | ForEach-Object { $_.Trim() })
    if ($f.Count -ne 4 -or $f[0] -notmatch '^[0-9A-Z]{4}$' -or ($f -contains '')) { $bad += $line.Substring(0, [math]::Min(30, $line.Length)); continue }
    $about[$f[0]] = @($f[1], $f[2], $f[3])
}
$html = Set-Block $html '/*B*/' $about
# Wikipedia の会社紹介(コード、記事名、紹介文をタブで区切ったもの)。about.txt にある会社は about.txt を使う。
$wiki = [ordered]@{}; $file = Join-Path $Dir 'about-wiki.txt'
if (Test-Path -LiteralPath $file) {
    foreach ($line in [IO.File]::ReadAllLines($file, $utf8)) {
        $f = @($line.Split("`t"))
        if ($f.Count -eq 3 -and $f[0] -match '^[0-9A-Z]{4}$' -and $f[2] -and -not $about.Contains($f[0])) { $wiki[$f[0]] = @($f[1], $f[2]) }
    }
}
$html = Set-Block $html '/*W*/' $wiki
[IO.File]::WriteAllText($page, $html, $utf8)
"Wikipedia の紹介を入れた会社: $($wiki.Count) 社"
"説明を入れた会社: $($about.Count) 社"
if ($bad.Count) { "形が合わず入れなかった行: $($bad -join ' / ')" }
