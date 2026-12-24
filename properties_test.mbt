///|
/// Duplicating a character already in the first alternative produces two
/// equal paths. A trailing anchor keeps both observable on failure.
test "ECMAScript property names and aliases" {
  for
    (prop, c) in [
      ("L", "あ"),
      ("Letter", "é"),
      ("General_Category=Letter", "あ"),
      ("gc=Lu", "Ω"),
      ("Script=Greek", "α"),
      ("sc=Grek", "Ω"),
      ("Script_Extensions=Hiragana", "ー"),
      ("scx=Kana", "ー"),
      ("sc=Common", "ー"),
      ("Nd", "٣"),
      ("Decimal_Number", "４"),
      ("White_Space", "\\u0085"),
      ("WSpace", "\\u0085"),
      ("Alphabetic", "𐐀"),
      ("ASCII_Hex_Digit", "F"),
      ("Emoji", "😀"),
      ("Emoji_Presentation", "😀"),
      ("Extended_Pictographic", "😀"),
      ("ID_Start", "中"),
      ("Assigned", "A"),
      ("Script=Kawi", "\\u{11F04}"),
      ("Script=Tai_Yo", "\\u{1E6C0}"),
    ] {
    let pattern = "^(?:\\p{" + prop + "}|" + c + ")*$"
    assert_true(
      @recheck.check(pattern, flags="u") is Vulnerable(Exponential),
      msg=prop,
    )
  }
  assert_true(
    @recheck.check("^(?:\\p{sc=Hira}|ー)*$", flags="u") is Safe(Linear),
  )
  assert_true(@recheck.check("^(?:\\P{ASCII}|a)*$", flags="u") is Safe(Linear))
  assert_true(@recheck.check("^(?:\\P{L}|字)*$", flags="u") is Safe(Linear))
  assert_true(@recheck.check("^(?:\\p{L}|\\P{L})*$", flags="u") is Safe(Linear))
  assert_true(@recheck.check("^[\\p{Any}]*$", flags="u") is Safe(Linear))
}

///|
test "simple folding and negative property order" {
  for f in ["iu", "iv"] {
    for
      (a, b) in [
        ("K", "K"),
        ("s", "ſ"),
        ("Σ", "ς"),
        ("σ", "ς"),
        ("ß", "ẞ"),
        ("𐐀", "𐐨"),
        ("\\w", "K"),
        ("[A-Z]", "ſ"),
      ] {
      assert_true(
        @recheck.check("^(" + a + "|" + b + ")*$", flags=f)
        is Vulnerable(Exponential),
        msg=a,
      )
    }
    assert_true(@recheck.check("^(ß|ss)*$", flags=f) is Safe(Linear))
    assert_true(@recheck.check("^(?:[^k]|K)*$", flags=f) is Safe(Linear))
    assert_true(@recheck.check("^(?:\\W|ſ)*$", flags=f) is Safe(Linear))
    assert_true(
      @recheck.check("^\\bK\\B(a|a)*$", flags=f) is Vulnerable(Exponential),
    )
    assert_true(
      @recheck.check("^(?:(Σ)\\1|ςσ)*$", flags=f) is Vulnerable(Exponential),
    )
    assert_true(@recheck.check("^(?:[^\\p{Ll}]|a)*$", flags=f) is Safe(Linear))
  }
  assert_true(
    @recheck.check("^(?:\\P{Ll}|a)*$", flags="iu") is Vulnerable(Exponential),
  )
  assert_true(@recheck.check("^(?:\\P{Ll}|a)*$", flags="iv") is Safe(Linear))
  assert_true(@recheck.check("^(?:[^a]|A)*$", flags="i") is Safe(Linear))
}

///|
test "v nested class set algebra" {
  assert_true(
    @recheck.check("^([\\p{Letter}&&\\p{ASCII}]|é)*$", flags="v")
    is Safe(Linear),
  )
  assert_true(
    @recheck.check("^([\\p{Letter}&&\\p{ASCII}]|Z)*$", flags="v")
    is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check("^([[a-z]--[aeiou]]|e)*$", flags="v") is Safe(Linear),
  )
  assert_true(
    @recheck.check("^([[a-z]--[aeiou]]|B)*$", flags="iv")
    is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check("^([[[a-z]--[aeiou]]&&[a-d]]|f)*$", flags="v")
    is Safe(Linear),
  )
  assert_true(
    @recheck.check("^([\\p{L}--\\p{ASCII}--\\p{sc=Greek}]|α)*$", flags="v")
    is Safe(Linear),
  )
  assert_true(
    @recheck.check("^([\\q{ab|cd}&&\\q{ab|ef}]|ab)*$", flags="v")
    is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check("^([\\q{ab|cd}--\\q{AB}]|ab)*$", flags="iv") is Safe(Linear),
  )
  assert_true(@recheck.check("^([\\q{ab}c])\\1$", flags="v") is Safe(Constant))
  assert_true(
    @recheck.check("^ab(?<=[\\q{ab}])(c|c)*$", flags="v")
    is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check("^([\\q{ab|a|}]|b)*$", flags="v") is Vulnerable(Exponential),
  )
}

///|
test "reject invalid properties and class syntax" {
  for
    name in [
      "letter", "Greek", "gc=Greek", "Script=greek", "script=Greek", "sc=Grek ",
      "IsLatin", "Block=Basic_Latin", "ASCII=Yes", "str:Basic_Emoji", "",
    ] {
    assert_true(
      @recheck.check("\\p{" + name + "}", flags="u") is Unknown(_),
      msg=name,
    )
  }
  for
    pattern in [
      "[a&&b--c]", "[a-z&&b]", "[ab&&c]", "[a&&]", "[--a]", "[a---b]", "[a&&&b]",
      "[a!!b]", "[a-]", "[()]", "[^\\q{ab}]", "\\q{ab}", "\\P{RGI_Emoji}", "[\\p{L}-a]",
    ] {
    assert_true(@recheck.check(pattern, flags="v") is Unknown(_), msg=pattern)
  }
  assert_true(@recheck.check("\\p{RGI_Emoji}", flags="u") is Unknown(_))
  assert_true(@recheck.check(".", flags="uv") is Unknown(_))
}

///|
test "Unicode properties of strings" {
  for
    name in [
      "Basic_Emoji", "Emoji_Keycap_Sequence", "RGI_Emoji_Modifier_Sequence", "RGI_Emoji_Flag_Sequence",
      "RGI_Emoji_Tag_Sequence", "RGI_Emoji_ZWJ_Sequence", "RGI_Emoji",
    ] {
    assert_true(
      @recheck.check("^\\p{" + name + "}$", flags="v") is Safe(Constant),
      msg=name,
    )
  }
  assert_true(@recheck.check("\\p{RGI_Emoji}", flags="v") is Safe(Linear))
  assert_true(
    @recheck.check("^(\\p{Basic_Emoji}|😀)*$", flags="v")
    is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check("^(\\p{Emoji_Keycap_Sequence}|1️⃣)*$", flags="v")
    is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check(
      "^([\\p{RGI_Emoji}&&\\q{🇯🇵|xy}]|🇯🇵)*$",
      flags="v",
    )
    is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check("^([\\p{RGI_Emoji}&&\\q{🇯🇵|xy}]|xy)*$", flags="v")
    is Safe(Linear),
  )
  assert_true(
    @recheck.check("^([\\p{RGI_Emoji}&&\\p{ASCII}]|A)*$", flags="v")
    is Safe(Linear),
  )
  assert_true(@recheck.check("[^\\p{RGI_Emoji}]", flags="v") is Unknown(_))
  assert_true(@recheck.check("^\\p{RGI_Emoji}+$", flags="v") is Unknown(_))
}
