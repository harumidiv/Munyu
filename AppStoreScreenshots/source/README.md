# App Store スクリーンショットの作り方

ゲーム画面（`raw/`、Git 管理外）に `screenshot.html` の見出しを重ねて、`../` の各フォルダに書き出します。

1. 作業コピーに `capture.patch` を当て、DEBUG ビルドを作る（アプリ本体には入れない）。
   `git worktree add --detach <場所> && cd <場所> && git apply <このフォルダ>/capture.patch`
2. `./capture.sh <Munyu.app> <撮影用シミュレータのUDID> [iphone|ipad|duo]`
   iPhone は 6.9インチの端末で撮る（切り欠きの余白が端末によって変わるため）。
3. `./render.sh [iphone|ipad|duo]`（Google Chrome が必要）

| フォルダ | App Store Connect の枠 |
|---|---|
| `iPhone_2868x1320` | iPhone 6.9インチ |
| `iPhone_2622x1206` | iPhone 6.3インチ |
| `iPad_2752x2064` | iPad 13インチ |
| `iPhoneDuo_2853x2007` | iPhone Duo（内側） |

見出しと位置は `screenshot.html` の `shots`、場面は `capture.patch` の `pose(for:)` で変えられます。
