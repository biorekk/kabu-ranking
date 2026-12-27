# 日本株ランキング

[English](#english)

気になる日本の会社を登録しておくと、毎日の値動きをランキングにして、いつもとちがう動きをした会社を知らせるプログラムです。

プログラムを書けない53歳が、AI（Claude）に「こうしてほしい」と言葉で頼んで作りました。**動きますが、直したほうがいいところがまだあるはずです。直してくれる人を探しています。**

![見本モードの画面。会社も株価も架空です](docs/screen.png)

（画面は見本です。会社も株価も、すべて架空です）

## できること

- 登録した会社を、前日比の順に並べる
- 急な値動きや、出来高（取引された株の数）の急な増え方を見つけて、黄色で知らせる
- 東証の全社から、大きく動いた会社を見つける
- 「説明」ボタンで、何をしている会社かを見る
- 急に動いた理由のメモ（`reasons.csv`）を画面に出す

## まず見本で動かす

Windowsだけで動きます。登録もお金もいりません。このフォルダで、次の1行を実行してください。

```powershell
powershell -ExecutionPolicy Bypass -File make-ranking.ps1 -Demo
```

`sample` フォルダに `ランキング.html` ができます。ブラウザで開くと、上の画面が出ます。

## 自分の会社で使う

必要なもの: Claude Code と、TradingViewの有料プラン（公式のMCPを使うため）

1. TradingViewの公式MCPをつなぎます。名前は `tradingview` にしてください。

   ```powershell
   claude mcp add --transport http --scope user tradingview https://mcp.tradingview.com/mcp
   ```

   そのあと `claude` を開き、`/mcp` から自分のアカウントで許可します。
2. [JPXの「東証上場銘柄一覧」](https://www.jpx.co.jp/markets/statistics-equities/misc/01.html)から `data_j.xlsx` をダウンロードして、一覧を作ります。

   ```powershell
   powershell -ExecutionPolicy Bypass -File make-list.ps1 -Xlsx data_j.xlsx
   ```
3. `sample\companies.csv` をこのフォルダにコピーして、見たい会社に書きかえます。
4. ランキングを作ります。

   ```powershell
   powershell -ExecutionPolicy Bypass -File make-ranking.ps1
   ```

## 直してほしいところ

- 会社の説明がない会社が、870社ほどあります（`about.txt` に1行足すだけで直せます）
- Wikipediaから入れた説明に、別の会社のものが混ざっているかもしれません
- MacやLinuxでは試していません
- TradingView以外のデータでも動くようにしたい
- 「異常な動き」の基準が、これでよいか自信がありません

直し方は [CONTRIBUTING.md](CONTRIBUTING.md) にあります。「ここが変」と教えてくれるだけでも助かります。

## 気をつけること

- **株価の入った画面やファイルを、公開しないでください。** TradingViewのデータは、自分で見るためのものです。使う前に、[TradingViewの規約](https://www.tradingview.com/policies/)（27. MCP Server）を自分で確かめてください。
- TradingViewの公式MCPは、**個人が、自分のために使う場合だけ**使えます。会社の仕事に使うこと、ほかの人も使えるサービスにつなぐこと、自動売買に使うことは、規約で禁止されています。
- 株価はためません。画面は毎回上書きし、取ったデータは消します。
- 株の売り買いをすすめるものではありません。まちがいがあるかもしれません。
- TradingView、JPX、Wikipedia とは関係のない、個人が作ったものです。

## ファイル

| ファイル | 役目 |
|---|---|
| `make-ranking.ps1` | ランキングを作る中心のプログラム |
| `list-view.ps1` | 「東証の全社」の画面 |
| `add-reasons.ps1` | 理由と会社の説明を画面に入れる |
| `fetch.ps1` / `fetch-market.ps1` | TradingViewの公式MCPから値を見る |
| `make-list.ps1` | JPXのファイルから会社の一覧を作る |
| `about.txt` | 会社の説明（手書き分） |
| `about-wiki.txt` | 会社の説明（Wikipediaから） |
| `sample` | 見本モード用の、架空のデータ |

## English

A small Windows tool that ranks the Japanese stocks you follow by daily price change and flags unusual moves (sharp rises or falls, volume spikes). The screen and documents are in Japanese.

I'm 53 and can't write code. I built this by telling an AI (Claude) what I wanted, so there is surely room for improvement. **Bug reports, suggestions and pull requests are welcome, in English or Japanese.**

**Try the demo** (Windows PowerShell 5.1; no account needed, all companies and prices are fictional):

```powershell
powershell -ExecutionPolicy Bypass -File make-ranking.ps1 -Demo
```

Then open `sample\ランキング.html` in your browser.

**Help wanted**

- Support for data sources other than TradingView
- macOS / Linux support (untested)
- Better rules for detecting unusual moves
- About 870 companies still have no description

**Please note**

- Real data needs Claude Code and a paid TradingView plan (official MCP server, personal non-commercial use only). Never post real prices or screenshots containing them.
- This is not investment advice. The project is not affiliated with TradingView, JPX or Wikipedia.

## ライセンス

- プログラムと `about.txt`: MIT License（[LICENSE](LICENSE)）
- `about-wiki.txt`: Wikipedia日本語版の記事の冒頭を短くしたものです。各行に記事名があります。[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/deed.ja) で使えます。
