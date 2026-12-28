# 直してくれる方へ

ありがとうございます。作った本人はプログラムを書けないので、むずかしい言葉は少なめだと助かります。

## 教えるだけでもOK

「Issues」から、どの画面で何が変だったかを書いてください。**株価の入った画面の写真は、のせないでください。** 見本モード（`-Demo`）の写真なら大丈夫です。

## 会社の説明を足す

`about.txt` に、1社1行で書きます。

```
証券コード|ひとことで言うと|主な仕事／主な商品|もうけ方と特徴
```

- 会社のホームページや決算の資料で確かめたことだけを、自分の言葉で書いてください
- 証券コードと会社名が合っているか、会社のホームページで確かめてください
- どのページで確かめたかを、Pull request に書いてください
- 株が上がる、下がるなどの予想は書かないでください

`about-wiki.txt` は、記事が別の会社のものだったら、その行を消してください。東証の会社名と合わない行は、画面に出ません。

## プログラムを直す

1. 直したら、次の3つが動くことを確かめてください。どれも架空の値だけを使い、通信はしません。

   ```powershell
   powershell -ExecutionPolicy RemoteSigned -File make-ranking.ps1 -Test
   powershell -ExecutionPolicy RemoteSigned -File make-ranking.ps1 -Demo
   powershell -ExecutionPolicy RemoteSigned -File tests\e2e.ps1
   ```

   `-Test` と `e2e.ps1` は、最後に `NG: 0` と出れば合格です。
2. 「Pull request」を送ってください。何を、なぜ直したかを短く書いてもらえると助かります。

## お願い

- `.ps1` ファイルは「UTF-8（BOM付き）」で保存してください。Windows PowerShell 5.1で文字化けします。
- 外から来た文字（会社名、理由、URLなど）を画面に入れるときは、`lib.ps1` の `ConvertTo-Safe`・`ConvertTo-SafeJson`・`ConvertTo-SafeUrl` を通してください。
- 取った株価を、ファイルに書かないでください（`ランキング.html` を除く）。
- 入れられないもの: 株価のデータ、TradingViewの画面から直接データを取る仕組み、取る量を増やす変更、自動で株を売り買いする仕組み
- `companies.csv` は、自分の持っている株が分かってしまうので、送らないでください（はじめから送られない設定です）
