# @ssssota/recheck

MoonBit 版 recheck の詳細診断を同期的に返す ESM パッケージです。

## サポート環境

| 環境 | サポート対象 | 動作確認済みのバージョン |
| --- | --- | --- |
| Node.js | 24 以上 | 24.22.3、26.15.0 |
| Chrome | 130 以上 | 159.0.8154.113 |
| Edge | 130 以上 | 未確認 |
| Firefox | 134 以上 | 未確認 |
| Safari | 26.2 以上 | 未確認 |

ブラウザーの最低バージョンは [Wasm GC と JS String Builtins の対応表](https://webassembly.org/features/) に基づきます。Edge は同じ Chromium 系の Chrome に準じます。JavaScript 版へのフォールバックはありません。Deno と Bun は未検証で、サポート対象外です。

## ブラウザーへの配布

ブラウザー向けバンドラーでは通常の `import` が `browser.js` を選びます。ESM のトップレベル `await` を有効にし、`new URL("./dist/binding.wasm", import.meta.url)` が参照するファイルも配布してください。モジュールの初期化時に Wasm を非同期で取得し、初期化後は Node.js と同じ同期関数 `check()` を使えます。

バンドラーを使わない場合は、パッケージ内の `browser.js`、`runtime.js`、`dist/binding.wasm` を同じディレクトリ構成で HTTP(S) 配信します。たとえば `/recheck/` に配置した場合は以下のように読み込みます。

```html
<script type="module">
  import { check } from "/recheck/browser.js";
  console.log(check("^.*a.*a$", "s").status);
</script>
```

## 使い方

```js
import { check } from "@ssssota/recheck";

const report = check("^.*a.*a$", "s");
if (report.status === "vulnerable") {
  console.log(report.complexity.summary, report.hotspot);
} else if (report.status === "unknown") {
  console.log(report.error.message);
}
```

`check(source, flags = "")` には区切りのスラッシュを含まないパターンとフラグを文字列で渡します。正規表現の実行は行いません。ホットスポットの `start` と `end` はパターン先頭からの UTF-16 オフセットで、終端は含みません。

計算量が定数または線形なら `safe`、二次以上の多項式または指数時間なら `vulnerable`、構文エラーや解析対象外の場合は `unknown` です。
