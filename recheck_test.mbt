///|
test "ordered matching" {
  assert_true(@recheck.check("^foo$") is Safe(Constant))
  assert_true(@recheck.check("foo") is Safe(Linear))
  assert_true(@recheck.check("^.*$") is Safe(Linear))
  assert_true(@recheck.check("(?:a|a|a)*", flags="y") is Safe(Linear))
  assert_true(@recheck.check("^(a|a)*$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(a+)+$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(a|aa)+b") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(ab|ac)*$") is Safe(Linear))
  assert_true(@recheck.check("^a*?") is Safe(Constant))
}

///|
test "polynomial degree" {
  assert_true(@recheck.check("a*b") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("^a*a*b") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("^a*a*a*b") is Vulnerable(Polynomial(3)))
  assert_true(@recheck.check("^a*b*c") is Safe(Linear))
  assert_true(@recheck.check("^a{2,4}b?$") is Safe(Constant))
}

///|
test "alphabet" {
  assert_true(@recheck.check("^([a-z]|\\w)*$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(\\d|\\D)*$") is Safe(Linear))
  assert_true(
    @recheck.check("^([A-Z]|a)*$", flags="i") is Vulnerable(Exponential),
  )
  assert_true(@recheck.check("^(あ|い)*$") is Safe(Linear))
  assert_true(@recheck.check("^(?:.|\\n)+$", flags="s") is Safe(Linear))
  assert_true(
    @recheck.check("^(?:.|\\n)+b$", flags="s") is Vulnerable(Exponential),
  )
}

///|
test "invalid, unsupported and bounded" {
  for
    s in ["[", "(", "a{3,2}", "(a)\\2", "(?=x", "a{61}", "[z-a]", "^*a", "a**"] {
    assert_true(@recheck.check(s) is Unknown(_))
  }
  assert_true(@recheck.check("", flags="x") is Unknown(_))
  assert_true(@recheck.check("", flags="ii") is Unknown(_))
}

///|
test "empty iterations cannot multiply paths" {
  assert_true(@recheck.check("^((a)*)*$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(a*)*") is Safe(Linear))
  assert_true(@recheck.check("^(?:a(?:b?)?)*$") is Safe(Linear))
  assert_true(@recheck.check("^(?:a?)*$") is Safe(Linear))
  assert_true(
    @recheck.check("^(?:a|\\x61|\\u0061)*$") is Vulnerable(Exponential),
  )
  assert_true(@recheck.check("\\u00xz") is Unknown(_))
}

///|
test "search and sticky mode" {
  assert_true(@recheck.check("a+b", flags="y") is Safe(Linear))
  assert_true(@recheck.check("a+b", flags="g") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("^a*a*$") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("^a*a*") is Safe(Linear))
  assert_true(@recheck.check("^a*a*ba*a*c") is Vulnerable(Polynomial(3)))
}

///|
/// Complexity expectations from upstream AutomatonCheckerSuite.
test "Scala automaton regression cases" {
  assert_true(@recheck.check("^$") is Safe(Constant))
  assert_true(@recheck.check("^((fi|bu)z{2}){1,2}$") is Safe(Constant))
  assert_true(@recheck.check("a*") is Safe(Linear))
  assert_true(@recheck.check("(a*)*") is Safe(Linear))
  assert_true(@recheck.check("^(\\w|\\W)*$", flags="i") is Safe(Linear))
  assert_true(@recheck.check("^(a()*a)*$") is Safe(Linear))
  assert_true(
    @recheck.check("^.*a.*a$", flags="s") is Vulnerable(Polynomial(2)),
  )
  assert_true(
    @recheck.check("^(.a)*a(.a)*a$", flags="s") is Vulnerable(Polynomial(2)),
  )
  assert_true(
    @recheck.check("^.*a.*a.*a$", flags="s") is Vulnerable(Polynomial(3)),
  )
}
