///|
priv struct Parser {
  offsets : Array[Int32]
  source : String
  chars : Array[Char]
  mut i : Int32
  dotall : Bool
  multiline : Bool
  mode : Mode
  mut groups : Int32
  names : Map[String, Int32]
  refs : Array[Expr]
}

///|
fn Parser::peek(p : Parser) -> Char? {
  p.chars.get(p.i)
}

///|
fn Parser::eat(p : Parser, c : Char) -> Bool {
  if p.peek() == Some(c) {
    p.i += 1
    true
  } else {
    false
  }
}

///|
fn Parser::take(p : Parser) -> Char raise Failure {
  guard p.peek() is Some(c) else { raise Reason("Unexpected end of pattern") }
  p.i += 1
  c
}

///|
pub fn parse(
  source : String,
  flags : String,
) -> (Expr, Bool, Mode) raise Failure {
  let seen : Map[Char, Bool] = Map([])
  for c in flags {
    if seen.contains(c) ||
      !(c is ('g' | 'y' | 's' | 'i' | 'd' | 'm' | 'u' | 'v')) {
      raise Reason("Invalid or unsupported flags")
    }
    seen[c] = true
  }
  if source.length() > 1024 {
    raise UnsupportedSyntax("Pattern too large")
  }
  let sets = seen.contains('v')
  if sets && seen.contains('u') {
    raise Reason("u and v are mutually exclusive")
  }
  let mode = Mode::{
    fold: seen.contains('i'),
    unicode: seen.contains('u') || sets,
    sets,
  }
  // Syntax is ASCII. In legacy mode keep one parser position per UTF-16
  // unit and read the exact literal from source, including surrogate halves.
  let chars = if mode.unicode {
    source.to_array()
  } else {
    Array::makei(source.length(), i => source.at(i).to_char().unwrap_or('�'))
  }
  let offsets = [0]
  for i, c in chars {
    offsets.push(offsets[i] + (if c.to_int() > 65535 { 2 } else { 1 }))
  }
  let p = Parser::{
    offsets,
    source,
    chars,
    i: 0,
    dotall: seen.contains('s'),
    multiline: seen.contains('m'),
    mode,
    groups: 0,
    names: Map([]),
    refs: [],
  }
  let tree = p.expression(0)
  if p.peek() != None {
    raise Reason("Unexpected closing parenthesis")
  }
  let used : Map[Int32, Bool] = Map([])
  for reference in p.refs {
    used[p.resolve(reference)] = true
  }
  let lowered = p.lower(tree, used)
  (lowered, lowered.anchored() || seen.contains('y'), mode)
}

///|
fn Expr::anchored(e : Expr) -> Bool {
  match e {
    Boundary(Start) => true
    Seq(xs) => !xs.is_empty() && xs[0].anchored()
    Alt(xs) => xs.all(x => x.anchored())
    Capture(_, x) => x.anchored()
    _ => false
  }
}

///|
fn Parser::name(p : Parser) -> String raise Failure {
  let buf = StringBuilder()
  let pos = p.i
  while !p.eat('>') {
    let c = p.take()
    if !(c is ('a'..<='z' | 'A'..<='Z' | '_' | '$')) &&
      !(p.i > pos + 1 && c is ('0'..<='9')) {
      raise Reason("Invalid capture name")
    }
    buf.write_char(c)
  }
  if p.i == pos + 1 {
    raise Reason("Empty capture name")
  }
  buf.to_string()
}

///|
fn Parser::group(p : Parser, depth : Int32) -> Expr raise Failure {
  let mut capture = true
  let mut behind = false
  let mut sign = None
  if p.eat('?') {
    behind = p.eat('<')
    capture = false
    if p.eat('=') {
      sign = Some(true)
    } else if p.eat('!') {
      sign = Some(false)
    } else if behind {
      let name = p.name()
      if p.names.contains(name) {
        raise Reason("Duplicate capture name")
      }
      p.names[name] = p.groups + 1
      capture = true
    } else if !p.eat(':') {
      raise UnsupportedSyntax("Unsupported group")
    }
  }
  if capture {
    p.groups += 1
  }
  let id = p.groups
  let inner = p.expression(depth + 1)
  if !p.eat(')') {
    raise Reason("Unclosed group")
  }
  if sign is Some(positive) {
    Look(inner, behind, positive)
  } else if capture {
    Capture(id, inner)
  } else {
    inner
  }
}

///|
fn Parser::resolve(p : Parser, e : Expr) -> Int32 raise Failure {
  match e {
    Backref(id) if id > 0 && id <= p.groups => id
    Named(name) => {
      guard p.names.get(name) is Some(id) else {
        raise Reason("Unknown capture name")
      }
      id
    }
    _ => raise Reason("Invalid back-reference")
  }
}

///|
fn Parser::lower(
  p : Parser,
  e : Expr,
  used : Map[Int32, Bool],
) -> Expr raise Failure {
  match e {
    Located(x, s, t) => Located(p.lower(x, used), s, t)
    Backref(_) | Named(_) => Backref(p.resolve(e))
    Capture(id, x) => {
      let body = p.lower(x, used)
      if !used.contains(id) {
        body
      } else {
        Capture(id, body)
      }
    }
    Seq(xs) => {
      let items = xs.map(x => p.lower(x, used))
      // A positive lookahead immediately replaying its only capture is
      // atomic. For a greedy single-character loop the end of the maximal
      // run is exactly the position where the same character cannot match.
      if p.refs.length() == 1 {
        for i = 1; i < items.length(); i = i + 1 {
          if items[i] is Located(Backref(id), _, _) &&
            items[i - 1]
            is Look(Seq([Capture(group, Seq([body]))]), false, true) &&
            group == id {
            match body {
              Repeat(Located(Atom(cs), s, t), _, None, true) => {
                items[i - 1] = body
                items[i] = Look(Located(Atom(cs), s, t), false, false)
              }
              Located(Atom(_), _, _) => {
                items[i - 1] = body
                items[i] = Seq([])
              }
              _ => ()
            }
          }
        }
      }
      Seq(items)
    }
    Alt(xs) => Alt(xs.map(x => p.lower(x, used)))
    Repeat(x, l, h, g) => Repeat(p.lower(x, used), l, h, g)
    Look(x, b, s) => Look(p.lower(x, used), b, s)
    _ => e
  }
}

///|
fn Parser::number(p : Parser) -> Int32 raise Failure {
  let mut n = 0
  let pos = p.i
  while p.peek() is Some('0'..<='9') {
    n = n * 10 + p.take().to_int() - 48
    if n > 60 {
      raise UnsupportedSyntax("Repetition too large")
    }
  }
  if p.i == pos {
    raise Reason("Expected repeat count")
  }
  n
}

///|
/// In non-Unicode mode a brace starts a quantifier only when the whole
/// count is present. Literal braces still have individual source spans.
fn Parser::starts_count(p : Parser) -> Bool {
  if p.peek() != Some('{') {
    return false
  }
  let mut j = p.i + 1
  while p.chars.get(j) is Some('0'..<='9') {
    j += 1
  }
  if j == p.i + 1 {
    return false
  }
  if p.chars.get(j) == Some(',') {
    j += 1
    while p.chars.get(j) is Some('0'..<='9') {
      j += 1
    }
  }
  p.chars.get(j) == Some('}')
}

///|
fn Parser::expression(p : Parser, depth : Int32) -> Expr raise Failure {
  if depth > 48 {
    raise UnsupportedSyntax("Nesting limit")
  }
  let branches = []
  for ;; {
    let items = []
    while p.peek() is Some(c) && !(c is (')' | '|')) {
      let pos = p.i
      let parsed = if p.eat('(') {
        p.group(depth)
      } else if p.eat('^') {
        Boundary(if p.multiline { LineStart } else { Start })
      } else if p.eat('$') {
        Boundary(if p.multiline { LineEnd } else { End })
      } else if c == '\\' && p.chars.get(p.i + 1) is Some('b' | 'B') {
        p.i += 2
        Boundary(if p.chars[p.i - 1] == 'b' { Word } else { NonWord })
      } else if c == '\\' && p.chars.get(p.i + 1) is Some('1'..<='9' | 'k') {
        p.i += 1
        let reference : Expr = if p.eat('k') {
          if !p.eat('<') {
            raise Reason("Expected capture name")
          }
          Named(p.name())
        } else {
          let mut id = 0
          while p.peek() is Some('0'..<='9') {
            id = id * 10 + p.take().to_int() - 48
            if id > 1024 {
              raise Reason("Invalid back-reference")
            }
          }
          Backref(id)
        }
        p.refs.push(reference)
        reference
      } else if p.eat('[') {
        p.char_class(0).expr(p.mode)
      } else if p.eat('.') {
        Atom({
          ranges: if p.dotall {
            []
          } else {
            line_ranges()
          },
          inverted: true,
        })
      } else {
        if c is ('*' | '+' | '?' | '^' | ']') ||
          (p.mode.unicode && c is ('{' | '}')) ||
          p.starts_count() {
          raise Reason("Unexpected metacharacter")
        }
        p.operand(false, 0).0.expr(p.mode)
      }
      let atom = if c == '(' || parsed is Boundary(_) {
        parsed
      } else {
        // In legacy mode a single astral literal emits two reads. Keep
        // both locations on the entire literal so highlighting stays valid.
        let mut s = p.offsets[pos]
        let mut t = p.offsets[p.i]
        if !p.mode.unicode {
          if s > 0 &&
            p.source.at(s).to_int() is (0xdc00..<=0xdfff) &&
            p.source.at(s - 1).to_int() is (0xd800..<=0xdbff) {
            s -= 1
          }
          if t < p.source.length() &&
            p.source.at(t).to_int() is (0xdc00..<=0xdfff) &&
            p.source.at(t - 1).to_int() is (0xd800..<=0xdbff) {
            t += 1
          }
        }
        Located(parsed, s, t)
      }
      let (min, max) = if p.eat('*') {
        (0, None)
      } else if p.eat('+') {
        (1, None)
      } else if p.eat('?') {
        (0, Some(1))
      } else if p.starts_count() && p.eat('{') {
        let lo = p.number()
        let hi = if !p.eat(',') {
          Some(lo)
        } else if p.peek() == Some('}') {
          None
        } else {
          Some(p.number())
        }
        if !p.eat('}') || (hi is Some(n) && n < lo) {
          raise Reason("Invalid quantifier")
        }
        (lo, hi)
      } else {
        items.push(atom)
        continue
      }
      if atom is (Boundary(_) | Look(_, true, _)) ||
        (p.mode.unicode && atom is Look(_, _, _)) {
        raise Reason("Invalid assertion quantifier")
      }
      items.push(Repeat(atom, min, max, !p.eat('?')))
    }
    branches.push(Seq(items))
    if !p.eat('|') {
      break
    }
  }
  if branches.length() == 1 {
    branches[0]
  } else {
    Alt(branches)
  }
}

///|
fn Parser::hex(p : Parser, width : Int32) -> Int32 raise Failure {
  let mut value = 0
  for _ in 0..<width {
    let c = p.take()
    let digit = match c {
      '0'..<='9' => c.to_int() - 48
      'a'..<='f' => c.to_int() - 87
      'A'..<='F' => c.to_int() - 55
      _ => raise Reason("Invalid hexadecimal escape")
    }
    value = value * 16 + digit
  }
  value
}

///|
fn Parser::unicode_escape(p : Parser) -> Int32 raise Failure {
  if p.mode.unicode && p.eat('{') {
    let pos = p.i
    let mut n = 0
    while !p.eat('}') {
      n = n * 16 + p.hex(1)
      if n > 0x10ffff {
        raise Reason("Code point out of range")
      }
    }
    if p.i == pos + 1 {
      raise Reason("Empty Unicode escape")
    }
    return n
  }
  let hi = p.hex(4)
  if p.mode.unicode &&
    hi >= 0xd800 &&
    hi <= 0xdbff &&
    p.peek() == Some('\\') &&
    p.chars.get(p.i + 1) == Some('u') &&
    p.chars.get(p.i + 2) != Some('{') {
    p.i += 2
    let lo = p.hex(4)
    if lo >= 0xdc00 && lo <= 0xdfff {
      return 0x10000 + (hi - 0xd800) * 1024 + lo - 0xdc00
    }
    p.i -= 6
  }
  hi
}

///|
fn Parser::unit_char(p : Parser, in_class : Bool) -> Charset raise Failure {
  let c = p.take()
  let n = if c != '\\' {
    if p.mode.unicode {
      c.to_int()
    } else {
      p.source.at(p.i - 1).to_int()
    }
  } else {
    let e = p.take()
    match e {
      'd' | 'D' => return { ranges: [(48, 57)], inverted: e == 'D', }
      'w' | 'W' => return { ranges: word_ranges(), inverted: e == 'W', }
      's' | 'S' =>
        return {
          ranges: [
            (9, 13),
            (32, 32),
            (160, 160),
            (5760, 5760),
            (8192, 8202),
            (8232, 8233),
            (8239, 8239),
            (8287, 8287),
            (12288, 12288),
            (65279, 65279),
          ],
          inverted: e == 'S',
        }
      'b' => 8
      'n' => 10
      'r' => 13
      't' => 9
      'v' => 11
      'f' => 12
      'x' => p.hex(2)
      'u' => p.unicode_escape()
      '0' if !(p.peek() is Some('0'..<='9')) => 0
      'c' => {
        let letter = p.take()
        if !(letter is ('a'..<='z' | 'A'..<='Z')) {
          raise Reason("Invalid control escape")
        }
        letter.to_int() & 31
      }
      'a'..<='z' | 'A'..<='Z' | '0'..<='9' =>
        raise UnsupportedSyntax("Unsupported escape or reference")
      _ => {
        if p.mode.unicode &&
          !(e
          is ('^'
          | '$'
          | '\\'
          | '.'
          | '*'
          | '+'
          | '?'
          | '('
          | ')'
          | '['
          | ']'
          | '{'
          | '}'
          | '|'
          | '/')) &&
          !(in_class && (e == '-' || (p.mode.sets && reserved(e)))) {
          raise Reason("Invalid Unicode identity escape")
        }
        if p.mode.unicode {
          e.to_int()
        } else {
          p.source.at(p.i - 1).to_int()
        }
      }
    }
  }
  if p.mode.fold && !p.mode.unicode && n > 127 {
    raise UnsupportedSyntax("Unsupported character or case folding")
  }
  { ranges: [(n, n)], inverted: false, }
}

///|
fn reserved(c : Char) -> Bool {
  c
  is ('!'
  | '#'
  | '$'
  | '%'
  | '&'
  | '*'
  | '+'
  | ','
  | '.'
  | ':'
  | ';'
  | '<'
  | '='
  | '>'
  | '?'
  | '@'
  | '^'
  | '~')
}

///|
fn Parser::check_punct(p : Parser) -> Unit raise Failure {
  guard p.peek() is Some(c) else { raise Reason("Unclosed class") }
  if c is ('(' | ')' | '[' | ']' | '{' | '}' | '/' | '-' | '|') ||
    (reserved(c) && p.chars.get(p.i + 1) == Some(c)) {
    raise Reason("Reserved character in Unicode set")
  }
}

///|
fn Parser::quoted(p : Parser) -> ClassSet raise Failure {
  if !p.eat('{') {
    raise Reason("Expected string disjunction")
  }
  let strings : Map[Array[Int32], Bool] = Map([])
  let chars = []
  for ;; {
    let seq = []
    while !(p.peek() is Some('|' | '}')) {
      p.check_punct()
      let unit = p.unit_char(true)
      guard unit.ranges is [(a, b)] && a == b && !unit.inverted else {
        raise Reason("Expected a string character")
      }
      seq.push(p.mode.canonical(a))
    }
    if seq is [n] {
      chars.push((n, n))
    } else {
      strings[seq] = true
    }
    if p.eat('}') {
      break
    }
    p.i += 1
  }
  {
    chars: p.mode.closure(normalized(chars)),
    strings,
    may_strings: !strings.is_empty(),
  }
}

///|
/// Keep the original code point for range endpoints. Escaped classes and
/// nested sets cannot become endpoints even if they contain a single point.
fn Parser::operand(
  p : Parser,
  inside : Bool,
  depth : Int32,
) -> (ClassSet, Int32?) raise Failure {
  if inside && p.mode.sets && p.eat('[') {
    return (p.char_class(depth + 1), None)
  }
  if p.peek() == Some('\\') && p.chars.get(p.i + 1) is Some(e) {
    if e is ('p' | 'P') {
      p.i += 2
      return (p.property(e == 'P'), None)
    }
    if inside && p.mode.sets && e == 'q' {
      p.i += 2
      return (p.quoted(), None)
    }
  }
  if inside && p.mode.sets {
    p.check_punct()
  }
  let cs = p.unit_char(inside)
  let single = if !cs.inverted && cs.ranges is [(a, b)] && a == b {
    Some(a)
  } else {
    None
  }
  (characters(p.mode.charset(cs)), single)
}

///|
fn Parser::char_class(p : Parser, depth : Int32) -> ClassSet raise Failure {
  if depth > 48 {
    raise UnsupportedSyntax("Nested class limit")
  }
  let inverted = p.eat('^')
  let mut result = characters([])
  let mut operation : SetOp? = None
  let mut first = true
  let mut has_range = false
  while !p.eat(']') {
    let op : SetOp = if !first &&
      p.mode.sets &&
      p.peek() == Some('&') &&
      p.chars.get(p.i + 1) == Some('&') {
      p.i += 2
      if p.peek() == Some('&') {
        raise Reason("Invalid intersection")
      }
      Intersect
    } else if !first &&
      p.mode.sets &&
      p.peek() == Some('-') &&
      p.chars.get(p.i + 1) == Some('-') {
      p.i += 2
      Subtract
    } else {
      Union
    }
    if !first {
      if operation is Some(previous) && previous != op {
        raise Reason("Mixed set operators require nesting")
      }
      operation = Some(op)
    }
    let (item, lo) = p.operand(true, depth)
    let rhs = if p.peek() == Some('-') &&
      p.chars.get(p.i + 1) != Some(']') &&
      !(p.mode.sets && p.chars.get(p.i + 1) == Some('-')) {
      p.i += 1
      let (_, hi) = p.operand(true, depth)
      guard lo is Some(a) && hi is Some(b) && a <= b else {
        raise Reason("Invalid class range")
      }
      has_range = true
      characters(p.mode.closure([(a, b)]))
    } else {
      item
    }
    if has_range && !(op is Union) {
      raise Reason("Nest ranges before set operations")
    }
    result = if first { rhs } else { result.combine(rhs, op) }
    first = false
  }
  if inverted {
    if result.may_strings {
      raise Reason("Cannot negate string set")
    }
    return characters(complement(result.chars, p.mode.max_char()))
  }
  result
}
