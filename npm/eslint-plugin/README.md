# @ssssota/eslint-plugin-recheck

`recheck/no-redos` は、バックトラックの計算量が二次以上の多項式または指数時間と判定された正規表現を報告します。

## サポート環境

ESLint と Oxlint のどちらも、プラグインの実行に **Node.js 24 以上**が必要です。検査対象のコードを実行する環境にはこの制約はありません。両方のプラグインが Wasm GC と JS String Builtins を使う `@ssssota/recheck` を読み込みます。

Windows の Node.js 24.22.3 と 26.15.0 で ESLint 10.17.0 と Oxlint 1.99.0 を動作確認済みです。Deno と Bun での実行は未検証で、サポート対象外です。

## ESLint

`eslint.config.mjs` で推奨設定を読み込むと、ルールがエラーとして有効になります。

```js
import recheck from "@ssssota/eslint-plugin-recheck";

export default [recheck.configs.recommended];
```

## Oxlint

`.oxlintrc.json` の `jsPlugins` に専用のサブパスを指定します。

```json
{
  "jsPlugins": ["@ssssota/eslint-plugin-recheck/oxlint"],
  "rules": { "recheck/no-redos": "error" }
}
```

## 検査対象

正規表現リテラルと、グローバルの `RegExp()` および `new RegExp()` を検査します。コンストラクターのパターンとフラグには文字列リテラルまたは式を含まないテンプレートリテラルを使えます。フラグは省略できます。

変数や式から組み立てたパターン、動的なフラグ、ローカルで定義された `RegExp` の呼び出しは追跡しません。解析結果が `unknown` の場合も報告しません。
