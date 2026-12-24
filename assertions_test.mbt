///|
test "finite backreferences preserve captured values" {
  assert_true(
    @recheck.check("^(?:(a)|b){2}(?<=ab)(?=c)\\1c(x|x)*$")
    is Vulnerable(Exponential),
  )
  assert_true(@recheck.check("^(?:()|a)*\\1$") is Safe(Linear))
  assert_true(@recheck.check("^(a|aa)\\1*$") is Safe(Linear))
  assert_true(@recheck.check("^(['\"])[^'\"]*\\1$") is Safe(Linear))
  assert_true(@recheck.check("^(?:(a)\\1|aA)*$") is Safe(Linear))
  assert_true(
    @recheck.check("^(?:(a)\\1|aA)*$", flags="i") is Vulnerable(Exponential),
  )
  assert_true(@recheck.check("^(?:\\1a|a)*(b)$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(?<sep>ab|cd)\\k<sep>$") is Safe(Constant))
  assert_true(@recheck.check("^(?:(?<x>[ab])\\k<x>|ab)*$") is Safe(Linear))
  assert_true(
    @recheck.check("^(?:(?<x>[ab])\\k<x>|bb)*$") is Vulnerable(Exponential),
  )
}

///|
test "lookahead priority and evaluation cost" {
  assert_true(@recheck.check("^(?:(?=a)a)*$") is Safe(Linear))
  assert_true(@recheck.check("^(?:(?!ab).)*$") is Safe(Linear))
  assert_true(@recheck.check("^(?=.*a)(?=.*b).*$") is Safe(Linear))
  assert_true(@recheck.check("^(?:a|b)*(?=c)") is Safe(Linear))
  assert_true(@recheck.check("^a+(?!a*b)") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("^a*(?=a*$)") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("^(?=(?:a|a)*$)") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(?!(?:a|a)*b)") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(?=a)(?!a)(a|a)*$") is Safe(Constant))
}

///|
test "lookbehind prefix and reverse cost" {
  assert_true(@recheck.check("^(?:(?<=a)b|a)*$") is Safe(Linear))
  assert_true(@recheck.check("^a*$(?<=a*)") is Safe(Linear))
  assert_true(@recheck.check("^(?:(?<=^|\\s)\\w+\\s*)*$") is Safe(Linear))
  assert_true(@recheck.check("^a*(?<=a)a*$") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("^(?:a(?<=^a*))*$") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("c?a+(?<=ba*)$") is Vulnerable(Polynomial(3)))
  assert_true(@recheck.check("^.*$(?<=^a*a*bc)") is Vulnerable(Polynomial(2)))
  assert_true(@recheck.check("^.*(?<=^(?:a|a)*bc)d") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(?:a|(?<=a)a)*$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(?:a|(?<!a)a)*$") is Safe(Linear))
}

///|
test "conservative upper bounds" {
  assert_true(@recheck.check("^([a-z]+)=\\1$") is Safe(Linear))
  assert_true(@recheck.check("^(a+)\\1*$") is Unknown(_))
  assert_true(@recheck.check("^(?=(a*))\\1a*b") is Safe(Linear))
  assert_true(@recheck.check("^(.)\\1$") is Safe(Constant))
  assert_true(@recheck.check("^(?=([ab]))\\1$") is Safe(Constant))
}

///|
test "assertion boundaries, nested assertions and empty captures" {
  assert_true(@recheck.check("^(?<=)(a|a)*$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(?<!)(a|a)*$") is Safe(Constant))
  assert_true(@recheck.check("^(?=(?!a)a)(a|a)*$") is Safe(Constant))
  assert_true(@recheck.check("^(?!(?=a)a)(a|a)*$") is Safe(Constant))
  assert_true(@recheck.check("^(?:(a)?\\1|a)*$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^((a)b)\\2\\1$") is Safe(Constant))
  assert_true(@recheck.check("^(?:([a-z])\\1|ab)*$") is Safe(Linear))
}

///|
test "reject malformed groups and references" {
  for
    s in [
      "(?<x>a)(?<x>b)", "(?<>a)", "(?<1>ab)", "\\k<missing>", "(?<x>a)\\k<x", "(?<=",
      "(?<!x)*", "(?!)(", "(a)\\12",
    ] {
    assert_true(@recheck.check(s) is Unknown(_))
  }
}

///|
test "mixed assertions use the same capture at the current position" {
  assert_true(@recheck.check("^(ab)(?<=\\1)(a|a)*$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(ab)(?<!\\1)(a|a)*$") is Safe(Constant))
  assert_true(
    @recheck.check("^(?<x>ab)(?=\\k<x>)ab(a|a)*$") is Vulnerable(Exponential),
  )
  assert_true(@recheck.check("^(ab)(?!\\1)ab(a|a)*$") is Safe(Constant))
  assert_true(@recheck.check("^a(?<=a$)(a|a)*$") is Safe(Constant))
  assert_true(@recheck.check("^a(?<!a$)(a|a)*$") is Vulnerable(Exponential))
  assert_true(@recheck.check("^(?=a(?<=a))a(a|a)*$") is Vulnerable(Exponential))
}
