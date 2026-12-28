# あとでやろメモ for Mac

[あとでやろメモ](https://github.com/Haradasn/atodeyaro-memo) の「今日の3つ」をMacのメニューバーで見て、その場でメモを書き足せるアプリです。SwiftUI製で、外部のライブラリは使っていません。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/today-dark.png">
  <img src="docs/today-light.png" alt="今日の3つが並び、下にメモを書く欄がある小さな画面" width="320">
</picture>

（メモの内容は架空のものです）

> 作りはじめの版です。ビルドは GitHub の Mac で確かめていますが、画面を実際に使っての確認はこれからです。

- **見る**: メニューバーの ✓ を押すと、優先順の上から3つが出ます。メモを押すとブラウザで開きます。
- **書く**: 開いたらそのまま打って Return。AIの整理が終わると、題名が入れ替わります。
- **なくさない**: メモは送る前にMacへ書きます。つながらないときは控えておき、つながったら同じキーで送るので、二重には登録されません。

## 必要なもの

- macOS 14 以降
- Apple の Command Line Tools（なければ `xcode-select --install`）。Xcode 本体は要りません。
- デプロイ済みの「あとでやろメモ」のURLと `API_TOKEN`

## 入れ方

```bash
git clone https://github.com/Haradasn/atodeyaro-menubar.git
cd atodeyaro-menubar
./install.sh
```

ビルドして `~/Applications` に入れ、起動します。メニューバーの ✓ を押し、URLと `API_TOKEN`（iPhoneのショートカットに入れたものと同じ値）を入れて「つなぐ」を押してください。

更新するときは `git pull` してから、もう一度 `./install.sh` を実行します。作り直したあとは、キーチェーンの使用を許可するか一度聞かれることがあります。この場でだけ有効な署名を使っていて、ビルドのたびに別のアプリと見なされるためです。

## トークンの扱い

- 保存先はこのMacのキーチェーンだけです。ファイルやログには書きません。
- 送り先は、入力したURLのサーバーだけです。`https` 以外は断り、別のURLへの転送（リダイレクト）にも従いません。
- 開いてすぐ出せるように、最後に読んだメモの一覧と未送信のメモを `~/Library/Application Support/io.github.haradasn.atodeyaro-menubar` に置きます。

消すときは、アプリと上のフォルダを捨て、「キーチェーンアクセス」で「あとでやろメモ」を削除します。

## 作り

| 場所 | 内容 |
| --- | --- |
| `Sources/AtodeyaroCore` | APIとの通信、未送信の控え、画面の状態。画面のコードを含まないので、Linuxでもテストできます |
| `Sources/AtodeyaroMenuBar` | SwiftUIの画面 |
| `build.sh` / `install.sh` | `.app` を組み立てる / 入れて開く |

```bash
swift test   # Macでは Xcode 本体が必要です
```

本物のサーバーにつなぐテストは、捨ててよい環境を指定したときだけ動きます。

```bash
ATODEYARO_TEST_URL=http://localhost:3000 ATODEYARO_TEST_TOKEN=... swift test --filter LiveServerTests
```

## ライセンス

[MIT](LICENSE)
