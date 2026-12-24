# recheck.mbt

MoonBit による正規表現のバックトラック計算量の静的解析です。
[recheck の Scala 版](https://github.com/makenowjust-labs/recheck/tree/a3750520c3df6e95b462ac599c5dab3eb8382cfe) のオートマトン解析を部分移植しています。上流の著作権表示と MIT ライセンスは [LICENSE.recheck](LICENSE.recheck) にあります。

## 使い方

`moon.pkg` で `"ssssota/recheck"` をインポートし、区切りのスラッシュを除いたパターンを渡します。

```mbt check
///|
test {
  assert_true(@recheck.check("^foo$") is Safe(Constant))
  assert_true(@recheck.check("a+b", flags="y") is Safe(Linear))
  assert_true(@recheck.check("a+b") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("^(a+)+$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(?<x>ab|cd)\\k<x>$") is Safe(Constant))
  assert_true(@recheck.check("^(?=.*a)(?=.*b).*$") is Safe(Linear))
  assert_true(@recheck.check("^a*(?<=a)a*$") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("^foo$", flags="m") is Safe(Linear))
  assert_true(@recheck.check("\\bword\\b") is Safe(Linear))
  assert_true(@recheck.check("^\\u{1F600}$", flags="u") is Safe(Constant))
  assert_true(@recheck.check("\\k<missing>") is Unknown(_))
}
```

リポジトリ直下で CLI を実行すると JSON を出力します。

```sh
moon run cmd/main -- '^foo$'
# ["Safe","Constant"]
moon run cmd/main -- 'a+b' y
# ["Safe","Linear"]
```

## 詳細診断とホットスポット

`check_detailed` の `result` は `check` と同じ判定です。計算量に影響する箇所は `hotspot.spots` から取得できます。

```mbt check
///|
test {
  let report = @recheck.check_detailed("^.*a.*a$", flags="s")
  assert_true(report.result is Vulnerable(Polynomial(2)))
  let spots = report.hotspot.spots
  assert_eq(spots.length(), 4)
  assert_true(spots[0].temperature is Hot)
  assert_eq((spots[0].start, spots[0].end), (1, 2))
  assert_true(spots[1].temperature is Warm)
  assert_true(spots[3].temperature is Cold)
}
```

CLI では `--details` で JSON、`--explain` で端末向けの診断を表示します。`NO_COLOR` 環境変数を設定すると、色の代わりに位置と温度を表示します。

```sh
moon run cmd/main -- --details '^.*a.*a$' s
moon run cmd/main -- --explain '^.*a.*a$' s
```

この例では、2 つの `.*` が同じ文字列を分け合うため、照合にかかる時間が最悪で入力長の 2 乗に比例します。量指定子を除いた、文字を消費する部分に色が付きます。

| 範囲 | 該当箇所 | 温度 | 意味 |
| --- | --- | --- | --- |
| `[1, 2)` | 最初の `.` | Hot（赤） | 反復するループ |
| `[3, 4)` | 最初の `a` | Warm（緑） | ループ間の移動 |
| `[4, 5)` | 2 番目の `.` | Hot（赤） | 反復するループ |
| `[6, 7)` | 最後の `a` | Cold（青） | 同じ照合経路で通るほかの部分 |

`start` は 0 始まり、`end` は範囲の直後です。`u` や `v` でも位置は元の正規表現の UTF-16 コード単位で表します。同じ範囲には最も高い温度を採用し、同じ温度の隣接範囲はまとめます。`report.format()` は範囲付きのテキスト、`report.format(color=true)` は ANSI 背景色付きのテキストを返します。

解析できない場合は `error` で構文エラーと未対応・解析上限を区別できます。近似解析の結果がある場合は `upper_bound` に計算量の上限とそのホットスポットが入ります。上限で示した経路は実際の照合では成立しないことがあります。

詳細 JSON は Scala 版の静的診断に合わせています。攻撃文字列の生成や実行検証は含まず、`attack` フィールドは出力しません。`runtimeAttack` は脆弱と判定した場合も `null`、`refutedAttacks` は空配列です。

## 判定の意味

JavaScript 形式の正規表現で、1 回の検索の最悪計算量を推定します。
`Safe` は定数時間または線形時間、`Vulnerable` は次数付き多項式時間または指数時間を表します。
`Unknown` は構文エラー、未対応の機能、解析上限のいずれかで、理由を文字列で返します。
特定のエンジンの最適化や実際の実行時間は検証しません。

- 文字、文字クラスと範囲、否定クラス、ドット、選択、キャプチャ、非キャプチャ、貪欲・非貪欲の量指定子に対応します。
- `^a|b$` では `a` に先頭、`b` に末尾の条件が付きます。`m` を指定すると `^` と `$` は行頭・行末にもマッチします。改行文字は LF、CR、U+2028、U+2029 です。
- `\b` は単語境界、`\B` は単語境界以外の位置を表します。単語文字は ASCII の英数字とアンダースコアで、`iu` と `iv` では `K` と `ſ` も含みます。文字クラス内の `[\b]` はバックスペースを表します。
- `\d`、`\s`、`\w` とその否定、`\0`、`\cJ` などの制御文字、`\xHH` と `\uHHHH` に対応します。
- 通常は UTF-16 のコード単位で解析します。`u` または `v` を指定すると Unicode コードポイント単位になり、`\u{1F600}` のようなエスケープも使えます。例えば `😀` は通常モードでは 2 単位、`u` では 1 文字です。
- `s` と `y`、ASCII の大文字小文字を無視する `i` に対応します。`g` と `d` は単一検索の判定に影響しません。
- 番号付き・名前付きの後方参照、肯定・否定の先読みと後読みを解析できます。
- ファザー、外部ランタイム、他の方言は含みません。

## Unicode プロパティと集合演算

`u` と `v` はどちらか一方を指定します。`\p{...}` と `\P{...}` には一般カテゴリ（`Letter`、`gc=Lu`）、スクリプト（`sc=Greek`）、スクリプト拡張（`scx=Hira`）、二値プロパティ（`Emoji` など）を指定できます。プロパティ名と値は大文字・小文字を区別します。

`iu` と `iv` は Unicode の単純ケースフォールディングを使います。`Σ` と `ς` は同一視し、`ß` と複数文字の `ss` は区別します。`\P{Ll}` は `iu` では補集合を取ってから大小文字を同一視し、`iv` では同一視してから補集合を取ります。

`v` では文字クラスの入れ子、積集合 `&&`、差集合 `--`、文字列の選択 `\q{ab|cd}`、絵文字の文字列プロパティを使えます。

```mbt check
///|
test {
  assert_true(@recheck.check("^\\p{Script=Greek}+$", flags="u") is Safe(Linear))
  assert_true(
    @recheck.check("^(Σ|ς)*$", flags="iu") is Vulnerable(Exponential),
  )
  assert_true(@recheck.check("^[[a-z]--[aeiou]]+$", flags="v") is Safe(Linear))
  assert_true(
    @recheck.check("^[\\q{ab|cd}&&\\q{cd|ef}]$", flags="v") is Safe(Constant),
  )
}
```

大きな文字列集合は集合演算で絞り込み、共通の接尾辞をまとめてから展開します。展開上限を超えても式全体の反復回数が有限なら、開始位置ごとの処理時間の上限は定数です。`^\p{RGI_Emoji}$` は `Safe(Constant)`、無制限の繰り返しを含む `^\p{RGI_Emoji}+$` は現在 `Unknown` です。

### Unicode データの更新

生成済みの [unicode_data.mbt](internal/unicode/unicode_data.mbt) を同梱しており、利用時のダウンロードは不要です。再生成には [Unicode 17.0.0 の UCD](https://www.unicode.org/Public/17.0.0/ucd/UCD.zip) を `_build/ucd/` に展開し、同じディレクトリに [emoji-sequences.txt](https://www.unicode.org/Public/17.0.0/emoji/emoji-sequences.txt) と [emoji-zwj-sequences.txt](https://www.unicode.org/Public/17.0.0/emoji/emoji-zwj-sequences.txt) を置きます。リポジトリ直下で `moonx tools/unicode.mbtx`、`moon fmt` の順に実行します。データの利用条件は [LICENSE.unicode](LICENSE.unicode) にあります。

## 後方参照と先読み・後読み

[backreference.mbt](internal/automaton/backreference.mbt) は `\1` や `\k<name>` で参照するキャプチャの値を状態に記録します。名前には ASCII の英数字と `_`、`$` を使えます。先頭は数字以外にしてください。未設定のグループへの参照は JavaScript と同じく空文字列として扱います。

捕捉値が無限にある場合や、状態数の上限で厳密に展開できない場合は、参照先の式または空文字列がマッチすると仮定して計算量の上限を調べます。線形以下と確認できた場合は `Safe`、それ以外は `Unknown` を返します。この場合の `Safe` の計算量は上限です。

[assertions.mbt](internal/automaton/assertions.mbt) は先読み `(?=...)`、`(?!...)` を残りの入力で、後読み `(?<=...)`、`(?<!...)` を直前までの入力で判定します。可変長の後読みにも対応し、[lookbehind.mbt](internal/automaton/lookbehind.mbt) で逆方向に照合するコストを計算します。後読みの中にさらに先読み・後読みがある場合や、先読み・後読みの中で捕捉した値を外から参照する場合など、一部の組み合わせでは `Unknown` を返します。

## JavaScript から使う

[Playground](playground/) では正規表現やフラグを編集し、計算量とホットスポットをブラウザー内で確認できます。リポジトリのルートで `pnpm install`、`pnpm --filter playground dev` の順に実行してください。

JS binding は Node.js とブラウザーに対応します。ESLint / Oxlint プラグインの実行には Node.js 24 以上が必要です。両パッケージとも Wasm GC と JS String Builtins を利用し、JavaScript 版へのフォールバックはありません。

| 実行環境 | サポート状況 |
| --- | --- |
| Node.js 24 以上 | Windows の 24.22.3 と 26.15.0 で binding、ESLint、Oxlint を動作確認済み |
| Node.js 23 以下 | サポート対象外 |
| Deno、Bun | 未検証、サポート対象外 |
| Chrome 130 以上、Edge 130 以上 | JS binding のみ。Chrome 159 で動作確認済み |
| Firefox 134 以上、Safari 26.2 以上 | JS binding のみ。実機未検証 |

ブラウザーの最低バージョンは必要な機能の対応状況に基づきます。[読み込み方法と配布時の注意点](npm/binding/README.md)も参照してください。

リポジトリのルートで `pnpm install`、`pnpm build` の順に実行すると、MoonBit の実装を Wasm GC 向けにコンパイルできます。`pnpm test` はビルド後に binding と両リンターのテストを実行します。

| パッケージ | 用途 |
| --- | --- |
| [@ssssota/recheck](npm/binding/) | 同期関数 `check(source, flags)` で詳細診断を取得 |
| [@ssssota/eslint-plugin-recheck](npm/eslint-plugin/) | ESLint の推奨設定と Oxlint 用の `./oxlint` エントリ |

## パッケージ構成

| ディレクトリ | 役割 |
| --- | --- |
| ルート | 公開 API、診断結果の整形、公開 API の回帰テスト |
| [cmd/main](cmd/main/) | ライブラリを呼び出す CLI |
| [internal/syntax](internal/syntax/) | 構文解析、文字クラス、構文木とソース位置 |
| [internal/automaton](internal/automaton/) | オートマトンの構築、計算量の判定、照合経路の追跡 |
| [internal/unicode](internal/unicode/) | Unicode データの検索とケースフォールディング |
| [tools](tools/) | データ生成用の MoonBit スクリプト |

外部からは `ssssota/recheck` をインポートします。各パッケージのテストは対象の `moon.pkg` と同じディレクトリに置きます。公開 API のテストには `*_test.mbt`、パッケージ内の非公開定義にアクセスするテストには `*_wbtest.mbt` を使います。

## 実装

[parser.mbt](internal/syntax/parser.mbt) で構文木を作り、[automaton.mbt](internal/automaton/automaton.mbt) で優先順位付きの NFA に変換します。
入力の末尾から決定化して、各接尾辞で成功できる状態を求めます。先に成功した選択肢より後の経路は解析対象から外します。
[complexity.mbt](internal/automaton/complexity.mbt) では同じ入力を読む経路の組を探索し、指数的な曖昧性 (EDA) と多項式の次数を決める曖昧性 (IDA) の連鎖を調べます。

解析資源を制限するため、パターン長は UTF-16 で 1024 単位、グループの深さは 48、明示的な反復回数は 60、NFA は 64 命令までです。決定化とグラフ探索にも状態数と作業量の上限があります。
`moon test` で上流の AutomatonCheckerSuite から移したケースと独自の回帰テストを実行できます。

