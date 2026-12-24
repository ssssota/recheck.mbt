///|
fn verify_spots(
  pattern : String,
  expected : Array[(Int32, Int32, @recheck.Temperature)],
  flags~ : String = "",
) -> Unit raise {
  let report = @recheck.check_detailed(pattern, flags~)
  assert_eq(report.result, @recheck.check(pattern, flags~))
  let actual = report.hotspot.spots.map(s => (s.start, s.end, s.temperature))
  assert_eq(actual, expected, msg=pattern)
}

///|
/// Expected locations from the Scala AutomatonCheckerSuite.
test "hotspot: exponential branches and prefix" {
  verify_spots("^(a|a|a)*$", [(2, 3, Hot), (4, 5, Hot), (6, 7, Hot)])
  verify_spots("^(a|a)*$", [(2, 3, Hot), (4, 5, Hot)])
  verify_spots("^x(?:a|a)*y$", [(1, 2, Cold), (5, 6, Hot), (7, 8, Hot)])
  verify_spots("^((a)*)*$", [(3, 4, Hot)])
  verify_spots("^(a|b|ab)*$", [(2, 3, Hot), (4, 5, Hot), (6, 8, Hot)])
  verify_spots("^(aa|b|aab)*$", [(2, 4, Hot), (5, 6, Hot), (7, 10, Hot)])
}

///|
test "hotspot: polynomial chain and priorities" {
  verify_spots(
    "^.*a.*a$",
    [(1, 2, Hot), (3, 4, Warm), (4, 5, Hot), (6, 7, Cold)],
    flags="s",
  )
  verify_spots(
    "^(.a)*a(.a)*a$",
    [(2, 4, Hot), (6, 7, Warm), (8, 10, Hot), (12, 13, Cold)],
    flags="s",
  )
  verify_spots(
    "^.*a.*a.*a$",
    [
      (1, 2, Hot),
      (3, 4, Warm),
      (4, 5, Hot),
      (6, 7, Warm),
      (7, 8, Hot),
      (9, 10, Cold),
    ],
    flags="s",
  )
  verify_spots(
    "^(.+?)aa\\b[^@]*@",
    [(2, 3, Hot), (6, 8, Warm), (10, 14, Hot)],
    flags="s",
  )
  verify_spots("^x[^]*a[^]*a$", [
    (1, 2, Cold),
    (2, 5, Hot),
    (6, 7, Warm),
    (7, 10, Hot),
    (11, 12, Cold),
  ])
}

///|
test "hotspot: lookahead" {
  verify_spots("^a+(?!a*b)", [(1, 2, Hot), (6, 7, Hot), (8, 9, Cold)])
  verify_spots("^a*(?=a*$)", [(1, 2, Hot), (6, 7, Hot)])
  verify_spots("^(?=(?:a|a)*$)", [(7, 8, Hot), (9, 10, Hot)])
  verify_spots("^(?!(?:a|a)*b)", [(7, 8, Hot), (9, 10, Hot)])
}

///|
test "hotspot: lookbehind" {
  verify_spots("^a*(?<=a)a*$", [(1, 2, Hot), (9, 10, Hot)])
  verify_spots("^(?:a(?<=^a*))*$", [(4, 5, Hot), (10, 11, Hot)])
  verify_spots("c?a+(?<=ba*)$", [(2, 3, Hot), (8, 9, Cold), (9, 10, Hot)])
  verify_spots("^.*$(?<=^a*a*bc)", [
    (1, 2, Hot),
    (9, 10, Hot),
    (11, 12, Hot),
    (13, 15, Cold),
  ])
  verify_spots("^.*(?<=^(?:a|a)*bc)d", [
    (1, 2, Hot),
    (11, 12, Hot),
    (13, 14, Hot),
    (16, 18, Cold),
  ])
  verify_spots("^(?:a|(?<=a)a)*$", [(4, 5, Hot), (12, 13, Hot)])
}

///|
test "hotspot: UTF-16 ranges and highlighting" {
  for flags in ["", "u", "v"] {
    verify_spots(
      "^😀(あ|あ)*$",
      [(1, 3, Cold), (4, 5, Hot), (6, 7, Hot)],
      flags~,
    )
    verify_spots("^(😀|😀)*$", [(2, 4, Hot), (5, 7, Hot)], flags~)
  }
  let report = @recheck.check_detailed("^.*a.*a$", flags="s")
  assert_eq(
    report.hotspot.highlight(report.source),
    "^\u{1b}[41m.\u{1b}[0m*\u{1b}[42ma\u{1b}[0m\u{1b}[41m.\u{1b}[0m*\u{1b}[44ma\u{1b}[0m$",
  )
  assert_eq(report.hotspot.highlight(""), "")
}

///|
test "diagnostics: safe, invalid and unsupported" {
  let safe = @recheck.check_detailed("^foo$", flags="u")
  assert_true(safe.result is Safe(Constant))
  assert_true(safe.unit_mode is Some(Utf16CodePoint))
  assert_true(safe.hotspot.spots.is_empty())
  assert_eq(safe.hotspot.highlight(safe.source), safe.source)
  let invalid = @recheck.check_detailed("[")
  assert_true(invalid.error is Some(InvalidRegExp(_)))
  assert_true(invalid.checker is None && invalid.unit_mode is None)
  let limit = @recheck.check_detailed("a{61}")
  assert_true(limit.error is Some(Unsupported(_)))
  let bound = @recheck.check_detailed("^([a-z]+)=\\1$")
  assert_true(bound.upper_bound is Some(b) && b.complexity is Linear)
  let unknown = @recheck.check_detailed("^(a+)\\1*$")
  assert_true(unknown.error is Some(Unsupported(_)))
  assert_true(unknown.unit_mode is Some(Utf16))
  assert_true(unknown.hotspot.spots.is_empty())
  assert_true(
    unknown.upper_bound is Some(b) &&
    b.complexity is Exponential &&
    !b.hotspot.spots.is_empty(),
  )
}

///|
test "hotspot: search loop, character classes and backreferences" {
  verify_spots("{{([\\s\\S]+?)}}", [(0, 2, Warm), (3, 9, Hot), (12, 13, Cold)])
  verify_spots("^(?:(a)\\1|aa)*$", [(5, 6, Hot), (7, 9, Hot), (10, 12, Hot)])
  verify_spots("^(?:(?<x>a)\\k<x>|aa)*$", [
    (9, 10, Hot),
    (11, 16, Hot),
    (17, 19, Hot),
  ])
  verify_spots("^(\\p{L}|a)*$", [(2, 7, Hot), (8, 9, Hot)], flags="u")
  assert_true(@recheck.check("{{", flags="u") is Unknown(_))
  assert_true(@recheck.check("{1}") is Unknown(_))
}

///|
test "detailed JSON has scalar unit mode and nullable fields" {
  let safe = @recheck.check_detailed("a")
  let expected : Json = {
    "source": "a",
    "flags": "",
    "dialect": { "name": "javascript" },
    "unitMode": "utf16",
    "status": "safe",
    "complexity": { "type": "linear", "summary": "linear", "isFuzz": false },
    "upperBound": null,
    "refutedAttacks": [],
    "checker": "automaton",
  }
  assert_eq(ToJson::to_json(safe), expected)
  let invalid = @recheck.check_detailed("[")
  let error : Json = {
    "source": "[",
    "flags": "",
    "dialect": { "name": "javascript" },
    "unitMode": null,
    "status": "unknown",
    "error": { "kind": "invalid", "message": "Unexpected end of pattern" },
    "upperBound": null,
    "refutedAttacks": [],
    "checker": null,
  }
  assert_eq(ToJson::to_json(invalid), error)
  let report = @recheck.check_detailed("^a*a*b")
  assert_true(report.format().contains("2nd degree polynomial"))
  assert_true(report.format().contains("hot [1, 2)"))
  assert_true(report.format(color=true).contains("\u{1b}[41m"))
  assert_true(!@recheck.check_detailed("\u{1b}[2J").format().contains("\u{1b}"))
}

///|
test "detailed JSON: polynomial degree and temperature" {
  let expected : Json = {
    "source": "^.*a.*a$",
    "flags": "s",
    "dialect": { "name": "javascript" },
    "unitMode": "utf16",
    "status": "vulnerable",
    "checker": "automaton",
    "complexity": {
      "type": "polynomial",
      "degree": 2,
      "summary": "2nd degree polynomial",
      "isFuzz": false,
    },
    "hotspot": [
      { "start": 1, "end": 2, "temperature": "hot" },
      { "start": 3, "end": 4, "temperature": "warm" },
      { "start": 4, "end": 5, "temperature": "hot" },
      { "start": 6, "end": 7, "temperature": "cold" },
    ],
    "runtimeAttack": null,
    "upperBound": null,
    "refutedAttacks": [],
  }
  assert_eq(
    ToJson::to_json(@recheck.check_detailed("^.*a.*a$", flags="s")),
    expected,
  )
}
