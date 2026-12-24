# recheck.mbt

Estimate the worst-case cost of a single search with a JavaScript regular
expression. recheck.mbt analyzes the pattern without running it and highlights
the parts that can cause excessive backtracking.

This project is a partial MoonBit port of the automaton checker in
[recheck](https://github.com/makenowjust-labs/recheck).

[Try the playground](https://ssssota.github.io/recheck.mbt/) ·
[JavaScript binding](npm/binding/) · [ESLint and Oxlint](npm/eslint-plugin/)

## MoonBit

Import `"ssssota/recheck"` in `moon.pkg`. Pass the pattern without the enclosing
slashes and supply flags separately.

```mbt check
///|
test {
  assert_true(@recheck.check("^foo$") is Safe(Constant))
  assert_true(@recheck.check("a+b", flags="y") is Safe(Linear))
  assert_true(@recheck.check("a+b") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("^(a+)+$") is Vulnerable(Exponential))
  assert_true(@recheck.check("[") is Unknown(_))
}
```

Why does `y` matter? A sticky search tries one starting position. Without
`y`, the engine can retry `a+b` at each position in a run of `a`s, making the
total work quadratic.

| Result | Worst-case cost |
| --- | --- |
| `Safe` | Constant or linear |
| `Vulnerable` | Polynomial of degree two or higher, or exponential |
| `Unknown` | Invalid syntax, an unsupported construct, or an analysis limit |

These estimates describe a backtracking model. Individual engines may optimize
a pattern differently. The port covers backreferences, lookaround, Unicode
property escapes, and `v` set operations. Some combinations, such as nested
lookaround, can return `Unknown`.

## Diagnostics

```mbt check
///|
test {
  let report = @recheck.check_detailed("^.*a.*a$", flags="s")
  assert_true(report.result is Vulnerable(Polynomial(2)))
  let first = report.hotspot.spots[0]
  assert_true(first.temperature is Hot)
  assert_eq((first.start, first.end), (1, 2))
}
```

The two `.*` loops can split the same input in many ways. **Hot** marks the
repeating parts, **Warm** the transitions between loops, and **Cold** the
rest of the highlighted path. Ranges use zero-based UTF-16 offsets with an
exclusive end, even with `u` or `v`.

From the repository root, use `--explain` for a terminal report or
`--details` for JSON.

```sh
moon run cmd/main -- --explain '^.*a.*a$' s
moon run cmd/main -- --details '^.*a.*a$' s
```

## JavaScript

```js
import { check } from "@ssssota/recheck";

const report = check("^.*a.*a$", "s");
console.log(report.status); // "vulnerable"
```

The binding uses Wasm GC and JS String Builtins. It supports Node.js 24+,
Chrome and Edge 130+, Firefox 134+, and Safari 26.2+. The
[`recheck/no-redos` rule](npm/eslint-plugin/) runs on Node.js 24+.

## Development

Run `moon test` for the MoonBit suite. With Node.js and pnpm installed,
run `pnpm install` followed by `pnpm test` to build the binding and test both
linters. Start the [local playground](playground/) with `pnpm --filter playground dev`.

To regenerate the bundled Unicode tables, extract the
[Unicode 17.0.0 UCD](https://www.unicode.org/Public/17.0.0/ucd/UCD.zip) into
`_build/ucd/`. Add [emoji-sequences.txt](https://www.unicode.org/Public/17.0.0/emoji/emoji-sequences.txt)
and [emoji-zwj-sequences.txt](https://www.unicode.org/Public/17.0.0/emoji/emoji-zwj-sequences.txt)
there, then run `moonx tools/unicode.mbtx` and `moon fmt`.

## License

[Apache-2.0](LICENSE). The [upstream Scala code](https://github.com/makenowjust-labs/recheck/tree/a3750520c3df6e95b462ac599c5dab3eb8382cfe)
is covered by the [MIT license](LICENSE.recheck). See [LICENSE.unicode](LICENSE.unicode)
for the Unicode data terms.
