# 日本株ランキング

[English](#english)

気になる日本の会社を登録しておくと、値動きをランキングにして、いつもとちがう動きをした会社を知らせるプログラムです。

プログラムを書けない53歳が、AI（Claude）に「こうしてほしい」と言葉で頼んで作りました。**動きますが、直したほうがいいところがまだあるはずです。直してくれる人を探しています。**

![見本モードの画面。会社も株価も架空です](docs/screen.png)

（画面は見本です。会社も株価も、すべて架空です）

## できること

- 登録した会社を、前日比の順に並べる
- 急な値動きや、出来高（取引された株の数）の急な増え方を見つけて、黄色で知らせる
- 東証の値上がり上位・値下がり上位・出来高急増の会社から、大きく動いた会社を見つける
- 「説明」ボタンで、何をしている会社かを見る
- 急に動いた理由のメモ（`reasons.csv`）を画面に出す

## まず見本で動かす

Windowsだけで動きます。登録もお金もいりません。**通信もしません。会社も株価も、すべて架空です。**

1. ダウンロードした `.ps1` ファイルを開いて、中身を確かめます。ネットで手に入れたプログラムは、動かす前に見るのが安全です。わからなければ、AIに「このプログラムは安全？」と聞く方法もあります。
2. 確かめたら、このフォルダでPowerShellを開き、次の2行を実行します。1行目は「中身を確かめたので動かしてよい」という印を付けるものです。

   ```powershell
   Get-ChildItem -Recurse -Filter *.ps1 | Unblock-File
   powershell -ExecutionPolicy RemoteSigned -File make-ranking.ps1 -Demo
   ```

`sample` フォルダに `ランキング.html` ができます。ブラウザで開くと、上の画面が出ます。

`-ExecutionPolicy RemoteSigned` は、この1回だけの設定です。パソコンの設定は変わりません。

## 自分が見たい会社で使う（個人で使う場合だけ）

ここからは**本物の株価**を使います。先に「[気をつけること](#気をつけること)」を読んでください。

必要なもの: Claude Code と、TradingViewの有料プラン（公式のMCPを使うため）

1. Claudeの設定で、**会話をAIの学習に使わない**ようにします。TradingViewの規約で、つないでいる間はそうするよう求められています。
2. TradingViewの公式MCPをつなぎます。名前は `tradingview` にしてください。

   ```powershell
   claude mcp add --transport http --scope user tradingview https://mcp.tradingview.com/mcp
   ```

   そのあと `claude` を開き、`/mcp` から自分のアカウントで許可します。
3. [JPXの「東証上場銘柄一覧」](https://www.jpx.co.jp/markets/statistics-equities/misc/01.html)から `data_j.xlsx` をダウンロードして、一覧を作ります。

   ```powershell
   powershell -ExecutionPolicy RemoteSigned -File make-list.ps1 -Xlsx data_j.xlsx
   ```
4. `sample\companies.csv` をこのフォルダにコピーして、見たい会社に書きかえます（450社まで）。「保有」の欄は、持っていれば `保有`、持っていなければ空にします。
5. 規約を自分で確かめたうえで、ランキングを作ります。

   ```powershell
   powershell -ExecutionPolicy RemoteSigned -File make-ranking.ps1 -RealData
   ```

理由のメモを出すときは、`reasons.csv` に `コード,理由,出典,日付` を書き、`add-reasons.ps1` を動かします。出典（https のURL）と日付（`2026-12-28` の形）の両方がないものは、画面に「未確認」と出ます。

## 画面の読み方と、わからないこと

- **株価が出るのは一部の会社だけです。** 登録した会社と、値上がり上位100社・値下がり上位100社・出来高急増（最大200社）です。空らんの会社は、株価を取りに行っていません。
- **取引日は、カレンダーからの推定です。** 取ったデータに取引日が入っていないためです。臨時の休みや、法律が変わった祝日はわかりません。
- **株価は遅れています。** 登録した会社と全社は別々に取るので、数分ずれることがあります。
- 「データなし」は取れなかった会社、「取引なし」は出来高が0だった会社です。取れない値を0とはしません。
- **異常な動きは、見落とすことも、まちがえることもあります。** 株式分割や配当の権利落ちで、大きく動いたように見えることがあります。ふだん静かな会社の動きは、登録していないと見つけられません。売買代金は「株価×出来高」のおおよその計算です。
- 会社の説明は、くわしい人が確かめたものではありません。Wikipediaの分は、東証の会社名と記事が合うかを機械で確かめ、合わないものは出しません。

## 失敗したとき

- 前の画面は消えずに残り、いちばん上に赤で「更新に失敗しました」と出ます。
- 登録した会社の3分の1より多くが取れなかったときも、失敗にします。
- 作ってから20時間たった画面を開くと、「いまの値ではありません」と出ます。

## 気をつけること

- **株価の入った画面やファイルを、公開しないでください。** TradingViewのデータは、自分で見るためのものです。
- 使う前に、[TradingViewの規約](https://www.tradingview.com/policies/)（3章と27章）を自分で確かめてください。2026年12月28日に読んだときは、個人が自分のために使う場合だけが認められていました。仕事に使うこと、ほかの人も使えるサービスにつなぐこと、データをためること、自動売買に使うことは禁止です。
- **毎日の自動実行や、このプログラムで値を並べ替えて判定する使い方が認められるかは、規約からははっきり読み取れません。** 気になる人は、TradingViewに聞くか、見本モードだけで使ってください。だから本物の株価は、`-RealData` を付けたときだけ取ります。
- 株価はファイルにためません。ただし、次の場所には残ることがあります。
  - `ランキング.html`（いちばん新しい1回分）。OneDriveなどのフォルダに置くと、クラウドにも写しができます。
  - バックアップソフトや、OneDriveの「以前の版」
  - Claudeに画面を読ませたり、`-Detail` の結果を見せたりしたときの、会話の記録
- `companies.csv` には、自分の持っている株が書いてあります。人に見せないでください。
- 株の売り買いをすすめるものではありません。まちがいがあるかもしれません。自動で売り買いする機能はなく、付ける予定もありません。
- TradingView、JPX、Wikipedia とは関係のない、個人が作ったものです。

## 直してほしいところ

- 会社の説明がない会社が、900社近くあります（`about.txt` に1行足すだけで直せます）
- MacやLinuxでは試していません
- TradingView以外のデータでも動くようにしたい
- 「異常な動き」の基準が、これでよいか自信がありません

直し方は [CONTRIBUTING.md](CONTRIBUTING.md) にあります。「ここが変」と教えてくれるだけでも助かります。

## ファイル

| ファイル | 役目 |
|---|---|
| `make-ranking.ps1` | ランキングを作る中心のプログラム |
| `lib.ps1` | 共通の部品（値の確認、判定、安全な書き方） |
| `list-view.ps1` | 「東証の全社」の画面 |
| `add-reasons.ps1` | 理由と会社の説明を画面に入れ直す |
| `fetch.ps1` / `fetch-market.ps1` | TradingViewの公式MCPから値を見る |
| `make-list.ps1` | JPXのファイルから会社の一覧を作る |
| `test.ps1` / `tests` | 動作の確認（架空の値だけ） |
| `about.txt` | 会社の説明（手書き分） |
| `about-wiki.txt` | 会社の説明（Wikipediaから） |
| `sample` | 見本モード用の、架空のデータ |

## English

A small Windows tool that ranks the Japanese stocks you follow by daily price change and flags unusual moves (sharp rises or falls, volume spikes). The screen and documents are in Japanese.

I'm 53 and can't write code. I built this by telling an AI (Claude) what I wanted, so there is surely room for improvement. **Bug reports, suggestions and pull requests are welcome, in English or Japanese.**

**Try the demo** (Windows PowerShell 5.1). It needs no account and no network, and every company and price in it is fictional. Please read the scripts first, then unblock and run them:

```powershell
Get-ChildItem -Recurse -Filter *.ps1 | Unblock-File
powershell -ExecutionPolicy RemoteSigned -File make-ranking.ps1 -Demo
```

Then open `sample\ランキング.html` in your browser.

**Real data (personal use only)**

- Real prices are fetched only when you add `-RealData`. This needs Claude Code and a paid TradingView plan (official MCP server).
- Read the [TradingView terms](https://www.tradingview.com/policies/) (sections 3 and 27) yourself first. When we read them on 2026-12-28, MCP data was for an individual's own non-commercial use only: no redistribution, no building datasets, no automated trading, and AI training on your conversations must be turned off while connected. Whether scheduled runs, or sorting and flagging the values with a script like this one, are allowed is not clear to us.
- Never post real prices or screenshots containing them. Prices are not written to temporary files, but the latest `ランキング.html` contains them, and so may cloud sync, backups and AI chat logs.

**Limits**

- Prices are shown only for your own list, the top 100 gainers, the top 100 losers and up to 200 volume spikes. Blank means "not fetched", not "no move".
- Prices are delayed. The trading day shown is estimated from a calendar.
- Flags can be wrong or miss moves (stock splits, ex-dividend days, quiet stocks).
- If an update fails, the old page stays but is clearly marked as old.
- This is not investment advice, and there is no trading function. The project is not affiliated with TradingView, JPX or Wikipedia.

**Help wanted**

- Support for data sources other than TradingView
- macOS / Linux support (untested)
- Better rules for detecting unusual moves
- Nearly 900 companies still have no description

## ライセンス

- プログラムと `about.txt`: MIT License（[LICENSE](LICENSE)）
- `about-wiki.txt`: Wikipedia日本語版の記事の冒頭を短くしたもの（変更あり）です。書いた人は、各記事の「履歴表示」で見られます。記事名は各行にあります。[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/deed.ja) で使えます。直して配るときも、同じライセンスにしてください。
