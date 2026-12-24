# recheck.mbt Playground

ECMAScript の正規表現とフラグを入力すると、計算量、ホットスポット、診断 JSON を表示します。入力はブラウザー内の Web Worker で静的に解析します。解析が約 10 秒を超えた場合は Worker を停止します。

## 起動

Node.js 24 以上、pnpm、MoonBit ツールチェーンを使います。リポジトリのルートで実行してください。

```sh
pnpm install
pnpm --filter playground dev
```

起動時にローカルの [JS binding](../npm/binding/) を Wasm GC 向けにビルドします。対応ブラウザーは Chrome 130 以上、Edge 130 以上、Firefox 134 以上、Safari 26.2 以上です。

## ビルドと検証

- `pnpm --filter playground build` で静的サイトを生成します。`playground/dist/client/` の内容を HTTP サーバーのルートに配置してください。
- `pnpm --filter playground typecheck` で型を検査します。
- `pnpm --filter playground test:browser` でビルド後に PC にインストールされた Chrome を使って動作を確認します。

## GitHub Pages

リポジトリの **Settings → Pages → Build and deployment → Source** で **GitHub Actions** を選択します。[Pages ワークフロー](../.github/workflows/pages.yml) は `main` への push または Actions 画面からの手動実行で、型チェックとビルドを行い、`playground/dist/client/` を公開します。

公開パスは GitHub Pages の設定から取得します。ローカルでプロジェクトサイトの配信を再現するには、環境変数 `PAGES_BASE_PATH` に `/recheck.mbt` を指定して `pnpm --filter playground test:browser` を実行します。
