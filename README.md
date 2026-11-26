# 丸秀（Maruhide）

Mac 用の軽いテキストエディタです。Windows の定番テキストエディタのような、日本語テキストを素直に扱える使い心地を目指しています。Swift + AppKit で書いています。

> 個人で作っているアプリで、既存の製品・会社とは関係ありません。

## 機能

- 行番号、桁ルーラー（カーソルのある桁を表示）、カーソル行の下線
- 改行 `↓`・タブ `›`・全角空白 `□`・`[EOF]` の表示
- 文字コードの自動判定（UTF-8 / Shift_JIS / EUC-JP / JIS / UTF-16）
- 保存時の文字コード・改行コード（CR+LF / LF / CR）の切り替え、文字コードを指定して開き直す
- 検索・置換（正規表現対応、すべて置換は 1 回の取り消しで戻せる）
- 指定行へ移動
- ステータスバーに行・列・全体の文字数（改行を除く）
- タブで複数の文書を表示、折り返し・タブ幅・文字サイズの切り替え

## 使えるようにするまで

完成品のアプリはリポジトリに入っていません。クローンしたあと、自分の Mac でビルドします。

### 必要なもの

- Apple シリコンの Mac（M1 以降）。Intel の Mac ではビルドできません
- macOS 13 以降
- Xcode、または Xcode のコマンドラインツール

コマンドラインツールが入っているかは、ターミナルで次を実行すると分かります。バージョンが出れば入っています。

```bash
swiftc --version
```

入っていなければ、次を実行して出てくる画面の指示に従ってください。

```bash
xcode-select --install
```

### 1. クローンしてビルドする

```bash
git clone https://github.com/keisukearai/Maruhide.git
```

```bash
cd Maruhide && ./build.sh
```

最後に `built: …/build/丸秀.app` と出れば成功です。1 分ほどかかります。

### 2. 起動する

```bash
open build/丸秀.app
```

Finder で `build/丸秀.app` をダブルクリックしても起動できます。

### 3. アプリケーションフォルダに入れる（任意）

Launchpad や Spotlight から起動したいときは、`/Applications` にコピーします。

```bash
ditto build/丸秀.app /Applications/丸秀.app
```

### 新しい版にするとき

丸秀を終了（⌘Q）してから、次を実行します。

```bash
git pull && ./build.sh && ditto build/丸秀.app /Applications/丸秀.app
```

## うまくいかないとき

- **`swiftc: command not found` などと出る**：コマンドラインツールが入っていません。`xcode-select --install` を実行してください。
- **`Permission denied` で `./build.sh` が動かない**：`chmod +x build.sh` を実行してからやり直してください。
- **ビルドした `.app` をほかの Mac に渡すと「開発元を確認できない」と出る**：配布用の署名をしていないためです。各自の Mac でビルドするか、受け取った側が Finder で右クリック →「開く」を選んでください。
- **日本語と半角の桁がルーラーとずれる**：表示に Osaka 等幅を使っています。入っていない Mac では Menlo になり、全角の幅がずれます。Font Book で「Osaka」を探してダウンロードすると直ります。

アイコンは `Icon/make_icon.swift` でビルドのたびに描いています。

## 主なキー操作

| 操作 | キー |
|---|---|
| 検索 | ⌘F |
| 置換 | ⌘R |
| 次を検索 / 前を検索 | ⌘G / ⇧⌘G |
| 指定行へ移動 | ⌘J |
| 記号表示の切り替え | ⌥⌘I |
