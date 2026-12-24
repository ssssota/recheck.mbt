///|
#derive(Eq, Debug)
pub(all) enum UnitMode {
  Utf16
  Utf16CodePoint
}

///|
#derive(Eq, Debug)
pub(all) enum ErrorKind {
  InvalidRegExp(String)
  Unsupported(String)
}

///|
/// A conservative bound may include paths that cannot occur in a match.
#derive(Eq, Debug)
pub struct UpperBound {
  complexity : Complexity
  hotspot : Hotspot
}

///|
/// The static checker's report. The original verdict is available in result.
/// Before parsing succeeds both unit_mode and checker are absent.
#derive(Eq, Debug)
pub struct DetailedDiagnostics {
  source : String
  flags : String
  dialect : String
  unit_mode : UnitMode?
  result : Diagnostics
  checker : String?
  error : ErrorKind?
  hotspot : Hotspot
  upper_bound : UpperBound?
}

///|
/// Collect source locations from the ambiguity analysis.
///
/// ```mbt check
/// test {
///   let report = @recheck.check_detailed("^(a|a)*$")
///   assert_true(report.result is Vulnerable(Exponential))
///   assert_eq(report.hotspot.spots.length(), 2)
/// }
/// ```
pub fn check_detailed(
  source : String,
  flags~ : String = "",
) -> DetailedDiagnostics {
  let info = Evidence::{
    analysis: @automaton.Evidence::new(),
    unit_mode: None,
    error: None,
  }
  let result = run_check(source, flags, Some(info))
  let spots = squash(info.analysis.trace)
  let upper_bound = info.analysis.upper_bound.map(c => UpperBound::{
    complexity: complexity_of(c),
    hotspot: spots,
  })
  {
    source,
    flags,
    dialect: "javascript",
    result,
    unit_mode: info.unit_mode,
    checker: if info.unit_mode is Some(_) {
      Some("automaton")
    } else {
      None
    },
    error: info.error,
    hotspot: if upper_bound is Some(_) {
      { spots: [], }
    } else {
      spots
    },
    upper_bound,
  }
}

///|
pub fn DetailedDiagnostics::status(self : DetailedDiagnostics) -> String {
  match self.result {
    Safe(_) => "safe"
    Vulnerable(_) => "vulnerable"
    Unknown(_) => "unknown"
  }
}

///|
pub fn Complexity::summary(self : Complexity) -> String {
  match self {
    Constant => "constant"
    Linear => "linear"
    Exponential => "exponential"
    Polynomial(n) => {
      let suffix = if (n % 100) is (11..<=13) {
        "th"
      } else {
        match n % 10 {
          1 => "st"
          2 => "nd"
          3 => "rd"
          _ => "th"
        }
      }
      "\{n}\{suffix} degree polynomial"
    }
  }
}

///|
fn complexity_json(c : Complexity) -> Json {
  match c {
    Polynomial(n) =>
      {
        "type": "polynomial",
        "degree": n,
        "summary": c.summary(),
        "isFuzz": false,
      }
    _ => { "type": c.summary(), "summary": c.summary(), "isFuzz": false }
  }
}

///|
pub impl ToJson for UpperBound with fn to_json(self) {
  { "complexity": complexity_json(self.complexity), "hotspot": self.hotspot }
}

///|
pub impl ToJson for ErrorKind with fn to_json(self) {
  match self {
    InvalidRegExp(message) => { "kind": "invalid", "message": message }
    Unsupported(message) => { "kind": "unsupported", "message": message }
  }
}

///|
pub impl ToJson for UnitMode with fn to_json(self) {
  match self {
    Utf16 => "utf16"
    Utf16CodePoint => "utf16-code-point"
  }
}

///|
fn[T : ToJson] nullable(value : T?) -> Json {
  match value {
    Some(v) => ToJson::to_json(v)
    None => Json::null()
  }
}

///|
pub impl ToJson for DetailedDiagnostics with fn to_json(self) {
  let fields : Map[String, Json] = {
    "source": Json::string(self.source),
    "flags": Json::string(self.flags),
    "dialect": Json::object({ "name": Json::string(self.dialect) }),
    "unitMode": nullable(self.unit_mode),
    "status": Json::string(self.status()),
    "upperBound": nullable(self.upper_bound),
    "refutedAttacks": Json::array([]),
    "checker": nullable(self.checker),
  }
  match self.result {
    Safe(c) => fields["complexity"] = complexity_json(c)
    Vulnerable(c) => {
      fields["complexity"] = complexity_json(c)
      fields["hotspot"] = ToJson::to_json(self.hotspot)
      fields["runtimeAttack"] = Json::null()
    }
    Unknown(_) => fields["error"] = nullable(self.error)
  }
  Json::object(fields)
}

///|
/// Keep user-supplied terminal controls out of the human-readable report.
/// Each replacement occupies the same number of UTF-16 units.
fn display_text(s : String) -> String {
  let buf = StringBuilder()
  for c in s {
    if c.to_int()
      is (0..<=31 | 127..<=159 | 0x2028..<=0x202e | 0x2066..<=0x2069) {
      buf.write_char('�')
    } else {
      buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
fn Hotspot::describe(self : Hotspot, source : String, color : Bool) -> String {
  if color {
    return self.highlight(source)
  }
  self.spots
  .iter()
  .map(s => {
    let name = match s.temperature {
      Hot => "hot"
      Warm => "warm"
      Cold => "cold"
    }
    "\{name} [\{s.start}, \{s.end})"
  })
  .join(", ")
}

///|
/// Format the report for a terminal. With color disabled, show UTF-16
/// offsets rather than ANSI background colors.
pub fn DetailedDiagnostics::format(
  self : DetailedDiagnostics,
  color~ : Bool = false,
) -> String {
  let source = display_text(self.source)
  let lines = [
    "Input       /\{source}/\{display_text(self.flags)}",
    "Dialect     JavaScript",
    "Status      \{self.status()}",
  ]
  match self.result {
    Safe(c) | Vulnerable(c) => lines.push("Complexity  \{c.summary()}")
    Unknown(msg) => {
      let kind = if self.error is Some(InvalidRegExp(_)) {
        "invalid RegExp"
      } else {
        "unsupported"
      }
      lines.push("Error       \{kind} (\{display_text(msg)})")
    }
  }
  if !self.hotspot.spots.is_empty() {
    lines.push("Hotspot     \{self.hotspot.describe(source,color)}")
  }
  if self.checker is Some(checker) {
    lines.push("Checker     \{checker}")
  }
  if self.upper_bound is Some(bound) {
    lines.push("Upper bound \{bound.complexity.summary()}")
    if !bound.hotspot.spots.is_empty() {
      lines.push("Bound spots \{bound.hotspot.describe(source,color)}")
    }
  }
  lines.iter().join("\n")
}
