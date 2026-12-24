///|
#derive(Eq, Debug, ToJson)
pub(all) enum Complexity {
  Constant
  Linear
  Polynomial(Int32)
  Exponential
}

///|
#derive(Eq, Debug, ToJson)
pub(all) enum Diagnostics {
  Safe(Complexity)
  Vulnerable(Complexity)
  Unknown(String)
}

///|
/// Estimate backtracking time for an ECMAScript pattern (without delimiters).
/// Unsupported syntax and exhausted analysis budgets return Unknown.
///
/// ```mbt check
/// test {
///   assert_true(@recheck.check("^foo$") is Safe(Constant))
/// }
/// ```
pub fn check(source : String, flags~ : String = "") -> Diagnostics {
  run_check(source, flags, None)
}

///|
fn run_check(source : String, flags : String, info : Evidence?) -> Diagnostics {
  try {
    let (tree, anchored, mode) = @syntax.parse(source, flags)
    if info is Some(d) {
      d.unit_mode = Some(if mode.unicode { Utf16CodePoint } else { Utf16 })
    }
    let result = complexity_of(
      @automaton.analyze(tree, anchored, mode, info.map(i => i.analysis)),
    )
    match result {
      Constant => Safe(Constant)
      Linear => Safe(Linear)
      c => Vulnerable(c)
    }
  } catch {
    Reason(s) => {
      if info is Some(d) {
        d.error = Some(
          if d.unit_mode is None {
            InvalidRegExp(s)
          } else {
            Unsupported(s)
          },
        )
      }
      Unknown(s)
    }
    UnsupportedSyntax(s) | NfaLimit(s) => {
      if info is Some(d) {
        d.error = Some(Unsupported(s))
      }
      Unknown(s)
    }
  }
}

///|
priv struct Evidence {
  mut unit_mode : UnitMode?
  mut error : ErrorKind?
  analysis : @automaton.Evidence
}

///|
fn complexity_of(c : @automaton.Complexity) -> Complexity {
  match c {
    Constant => Constant
    Linear => Linear
    Polynomial(n) => Polynomial(n)
    Exponential => Exponential
  }
}
