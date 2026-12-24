///|
test "UTF-16 code units and Unicode code points" {
  // In legacy mode the class contains two separate surrogate units.
  let pattern = "^(?:[😀]|😀)*$"
  assert_true(@recheck.check(pattern) is Vulnerable(Exponential))
  assert_true(@recheck.check(pattern, flags="u") is Vulnerable(Exponential))
  let width = "^(?=.$)😀(a|a)*$"
  assert_true(@recheck.check(width, flags="u") is Safe(Constant))
  let one = "^😀(?<=^.)(a|a)*$"
  assert_true(@recheck.check(one) is Safe(Constant))
  assert_true(@recheck.check(one, flags="u") is Vulnerable(Exponential))
  let two = "^😀(?<=^..)(a|a)*$"
  assert_true(@recheck.check(two) is Vulnerable(Exponential))
  assert_true(@recheck.check(two, flags="u") is Safe(Constant))
  assert_true(
    @recheck.check("^(?:😀|\\uD83D\\uDE00)*$") is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check("^(?:😀|\\uD83D\\uDE00)*$", flags="u")
    is Vulnerable(Exponential),
  )
}

///|
test "Unicode escapes, ranges and references" {
  assert_true(
    @recheck.check("^(?:[😀-🙏]|\\u{1F601})*$", flags="u")
    is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check("^(?:[^\\u{0}-\\u{FFFF}]|😀)*$", flags="u")
    is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check("^(?:[\\D]|😀)*$", flags="u") is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check("^(?:[\\u{10FFFF}]|a)*$", flags="u") is Safe(Linear),
  )
  assert_true(
    @recheck.check("^(?:(?<x>😀)\\k<x>|😀😀)*$", flags="u")
    is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check("^(?:(😀)\\1|😀😀)*$") is Vulnerable(Exponential),
  )
  assert_true(
    @recheck.check("^(?:\\cJ|\\n)*$", flags="u") is Vulnerable(Exponential),
  )
  assert_true(@recheck.check("^(?:\\0|\\x00)*$") is Vulnerable(Exponential))
}

///|
test "Unicode syntax errors and unsupported features" {
  for
    pattern in [
      "\\u{}", "\\u{110000}", "\\u{XYZ}", "\\u{42", "\\-", "(?=a)*", "\\p{Nonexistent}",
      "\\c0", "\\01",
    ] {
    assert_true(@recheck.check(pattern, flags="u") is Unknown(_))
  }
  assert_true(@recheck.check("^[\\-]$", flags="u") is Safe(Constant))
  assert_true(@recheck.check("a", flags="uu") is Unknown(_))
}
