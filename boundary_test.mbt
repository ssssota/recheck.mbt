///|
/// Expectations from AutomatonCheckerSuite and ReDoSSuite.
test "Scala word boundary cases" {
  assert_true(@recheck.check("^([a:]|\\b)*$") is Safe(Linear))
  assert_true(@recheck.check("^(a(\\b)*:)*$") is Safe(Linear))
  assert_true(
    @recheck.check("^(.+?)aa\\b[^@]*@", flags="s") is Vulnerable(Polynomial(2)),
  )
  assert_true(
    @recheck.check("^(?:-(\\ba)\\1|-aa)*$") is Vulnerable(Exponential),
  )
}

///|
test "ECMAScript word classification and input edges" {
  for c in ["a", "Z", "0", "_"] {
    assert_true(
      @recheck.check("^\\b" + c + "\\B(a|a)*$") is Vulnerable(Exponential),
    )
    assert_true(@recheck.check("^\\B" + c + "(a|a)*$") is Safe(Constant))
  }
  for c in ["é", "あ", "!", " "] {
    assert_true(
      @recheck.check("^\\B" + c + "\\b(a|a)*$") is Vulnerable(Exponential),
    )
    assert_true(@recheck.check("^\\b" + c + "(a|a)*$") is Safe(Constant))
  }
  // A different word character can stop a run of 'a' without a boundary.
  assert_true(@recheck.check("^(a|a)*\\b") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(\\w|\\w)*\\b") is Safe(Linear))
  assert_true(@recheck.check("^(a|a)*\\B$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^\\b\\B(a|a)*$") is Safe(Constant))
  assert_true(@recheck.check("^([\\b]|\\x08)*$") is Vulnerable(Exponential))
  assert_true(@recheck.check("\\b*") is Unknown(_))
}

///|
test "boundary assertions preserve input order during backward search" {
  assert_true(
    @recheck.check("^ab(?<=\\bab\\B)(a|a)*$") is Vulnerable(Exponential),
  )
  assert_true(@recheck.check("^ab(?<=\\bab\\b)(a|a)*$") is Safe(Constant))
  assert_true(@recheck.check("^ab(?<!\\bab\\B)(a|a)*$") is Safe(Constant))
  assert_true(@recheck.check("^a(?=\\Ba)(a|a)*$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^a(?=\\ba)(a|a)*$") is Safe(Constant))
}

///|
test "multiline input and line edges" {
  assert_true(@recheck.check("^foo$", flags="m") is Safe(Linear))
  assert_true(@recheck.check("^foo$", flags="my") is Safe(Constant))
  for c in ["\\n", "\\r", "\\u2028", "\\u2029"] {
    let pattern = "^x$" + c + "^(a|a)*$"
    assert_true(@recheck.check(pattern, flags="m") is Vulnerable(Exponential))
    assert_true(@recheck.check(pattern) is Safe(Constant))
    assert_true(
      @recheck.check("^x" + c + "(?<=x$" + c + "^)(a|a)*$", flags="my")
      is Vulnerable(Exponential),
    )
  }
  assert_true(@recheck.check("^x$\\x85^(a|a)*$", flags="my") is Safe(Constant))
  assert_true(
    @recheck.check("^x$\\r^$\\n^(a|a)*$", flags="my") is Vulnerable(Exponential),
  )
  assert_true(@recheck.check("a", flags="mm") is Unknown(_))
}

///|
test "anchors bind to a single alternative" {
  assert_true(@recheck.check("^a|b$") is Safe(Linear))
  assert_true(@recheck.check("^a|^b$") is Safe(Constant))
  assert_true(@recheck.check("^a|b+c$") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("^(a|b)$") is Safe(Constant))
  assert_true(@recheck.check("^a|b$*") is Unknown(_))
}
