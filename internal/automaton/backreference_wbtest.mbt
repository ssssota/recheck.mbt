///|
test "finite specialization stays within state limit" {
  let (x, a, f) = @syntax.parse("^(?:([a-z])\\1|ab)*$", "")
  let result = compile(x, a, f, None) catch {
    Reason(msg) | NfaLimit(msg) | UnsupportedSyntax(msg) => fail(msg)
  }
  assert_true(result is Linear)
}
