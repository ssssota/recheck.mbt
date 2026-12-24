///|
pub fn Mode::canonical(m : Mode, n : Int32) -> Int32 {
  if !m.fold {
    n
  } else if m.unicode {
    @unicode.fold(n)
  } else if n >= 65 && n <= 90 {
    n + 32
  } else {
    n
  }
}

///|
fn normalized(rs : Array[(Int32, Int32)]) -> Array[(Int32, Int32)] {
  rs.sort_by((a, b) => a.0.compare(b.0))
  let out : Array[(Int32, Int32)] = []
  for (lo, hi) in rs {
    let i = out.length() - 1
    if i >= 0 && lo <= out[i].1 + 1 {
      out[i] = (out[i].0, out[i].1.max(hi))
    } else {
      out.push((lo, hi))
    }
  }
  out
}

///|
fn complement(
  rs : Array[(Int32, Int32)],
  limit : Int32,
) -> Array[(Int32, Int32)] {
  let out = []
  let mut lo = 0
  for (a, b) in rs {
    if lo < a {
      out.push((lo, a - 1))
    }
    lo = b + 1
  }
  if lo <= limit {
    out.push((lo, limit))
  }
  out
}

///|
fn intersection(
  a : Array[(Int32, Int32)],
  b : Array[(Int32, Int32)],
) -> Array[(Int32, Int32)] {
  let out = []
  let mut i = 0
  let mut j = 0
  while i < a.length() && j < b.length() {
    let lo = a[i].0.max(b[j].0)
    let hi = a[i].1.min(b[j].1)
    if lo <= hi {
      out.push((lo, hi))
    }
    if a[i].1 < b[j].1 {
      i += 1
    } else {
      j += 1
    }
  }
  out
}

///|
/// Include every member of a simple-fold equivalence class, including
/// cases with several sources such as sigma and final sigma.
pub fn Mode::closure(
  m : Mode,
  rs : Array[(Int32, Int32)],
) -> Array[(Int32, Int32)] {
  if !m.fold || rs.is_empty() {
    return rs
  }
  let cs = Charset::{ ranges: rs, inverted: false, }
  let targets : Map[Int32, Bool] = Map([])
  let extra = []
  if !m.unicode {
    for n in 65..<91 {
      if cs.has(n) || cs.has(n + 32) {
        extra.push((n, n))
        extra.push((n + 32, n + 32))
      }
    }
    return normalized(rs + extra)
  }
  for a, b in @unicode.folds() {
    if cs.has(a) || cs.has(b) {
      targets[b] = true
    }
  }
  for a, b in @unicode.folds() {
    if targets.contains(b) {
      extra.push((a, a))
      extra.push((b, b))
    }
  }
  if extra.is_empty() {
    rs
  } else {
    normalized(rs + extra)
  }
}

///|
fn Mode::charset(m : Mode, cs : Charset) -> Array[(Int32, Int32)] {
  let rs = m.closure(cs.ranges)
  if cs.inverted {
    complement(rs, m.max_char())
  } else {
    rs
  }
}

///|
priv struct ClassSet {
  chars : Array[(Int32, Int32)]
  strings : Map[Array[Int32], Bool]
  may_strings : Bool
}

///|
fn characters(chars : Array[(Int32, Int32)]) -> ClassSet {
  { chars, strings: Map([]), may_strings: false, }
}

///|
#derive(Eq)
priv enum SetOp {
  Union
  Intersect
  Subtract
}

///|
fn ClassSet::combine(a : ClassSet, b : ClassSet, op : SetOp) -> ClassSet {
  let strings : Map[Array[Int32], Bool] = Map([])
  match op {
    Union => {
      for s, _ in a.strings {
        strings[s] = true
      }
      for s, _ in b.strings {
        strings[s] = true
      }
      {
        chars: normalized(a.chars + b.chars),
        strings,
        may_strings: a.may_strings || b.may_strings,
      }
    }
    Intersect => {
      for s, _ in a.strings {
        if b.strings.contains(s) {
          strings[s] = true
        }
      }
      {
        chars: intersection(a.chars, b.chars),
        strings,
        may_strings: a.may_strings && b.may_strings,
      }
    }
    Subtract => {
      for s, _ in a.strings {
        if !b.strings.contains(s) {
          strings[s] = true
        }
      }
      {
        chars: intersection(a.chars, complement(b.chars, 0x10ffff)),
        strings,
        may_strings: a.may_strings,
      }
    }
  }
}

///|
fn ClassSet::expr(s : ClassSet, mode : Mode) -> Expr {
  let atom : Expr = Atom({ ranges: s.chars, inverted: false, })
  if s.strings.is_empty() {
    return atom
  }
  // Factor strings with the same suffix. For example all the keycaps
  // use the same two trailing code points and need only three reads.
  let groups : Map[Array[Int32], Array[(Int32, Int32)]] = Map([])
  for word, _ in s.strings {
    if word.is_empty() {
      continue
    }
    let tail = word[1:].to_owned()
    if !groups.contains(tail) {
      groups[tail] = []
    }
    groups[tail].push((word[0], word[0]))
  }
  let branches : Array[Expr] = []
  let mut units = 0
  let suffixes = groups.keys().to_array()
  suffixes.sort_by((a, b) => b.length().compare(a.length()))
  for tail in suffixes {
    units += tail.length() + 1
    if units > 64 {
      return LargeStringSet
    }
    let chars = mode.closure(normalized(groups[tail]))
    let seq : Array[Expr] = [Atom({ ranges: chars, inverted: false, })]
    for c in tail {
      seq.push(Atom({ ranges: mode.closure([(c, c)]), inverted: false, }))
    }
    branches.push(Seq(seq))
  }
  if !s.chars.is_empty() {
    branches.push(atom)
  }
  if s.strings.contains([]) {
    branches.push(Seq([]))
  }
  Alt(branches)
}

///|
fn Parser::property(p : Parser, neg : Bool) -> ClassSet raise Failure {
  if !p.mode.unicode || !p.eat('{') {
    raise Reason("Expected Unicode property")
  }
  let buf = StringBuilder()
  while !p.eat('}') {
    let c = p.take()
    if !(c is ('A'..<='Z' | 'a'..<='z' | '_' | '0'..<='9' | '=')) {
      raise Reason("Invalid property name")
    }
    buf.write_char(c)
  }
  let name = buf.to_string()
  if @unicode.property_ranges(name) is Some(rs) {
    // In u, a negative property is complemented before case closure.
    // In v, all operands are closed before the set operations.
    if neg && !p.mode.sets {
      return characters(p.mode.closure(complement(rs, 0x10ffff)))
    }
    return characters(p.mode.charset({ ranges: rs, inverted: neg, }))
  }
  if neg || !p.mode.sets {
    raise Reason("Unknown or unsupported Unicode property")
  }
  guard @unicode.string_property(name) is Some((chars, words)) else {
    raise Reason("Unknown Unicode string property")
  }
  let strings : Map[Array[Int32], Bool] = Map([])
  for word in words {
    strings[word.map(c => p.mode.canonical(c))] = true
  }
  { chars: normalized(chars), strings, may_strings: true, }
}
