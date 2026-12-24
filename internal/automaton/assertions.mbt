///|
/// Guards apply at the current input position. Probe paths contribute work
/// even if the assertion fails, but cannot accept the enclosing expression.
priv struct Path {
  pc : Int32
  yes : UInt64
  no : UInt64
  past_yes : UInt64
  past_no : UInt64
  positions : Int32
  probe : Bool
  scope : UInt64
  owner : UInt64
}

///|
fn Path::enabled(
  p : Path,
  head : UInt64,
  prefix : UInt64,
  position : Int32,
) -> Bool {
  (p.positions & position) != 0 &&
  (head & p.yes) == p.yes &&
  (head & p.no) == 0 &&
  (prefix & p.past_yes) == p.past_yes &&
  (prefix & p.past_no) == 0
}

///|
fn Builder::expand(
  b : Builder,
  origins : Array[Int32],
  q : Int32,
  stops : UInt64,
  p : Path,
  out : Array[Path],
) -> Unit raise Failure {
  b.fuel -= 1
  if b.fuel < 0 {
    raise Reason("Epsilon path limit")
  }
  let bit = 1UL << q
  // Every cycle goes through an Optional entry. Block its continuation
  // only on the branch that must consume before returning. A loop that
  // exited may be entered again by a new iteration of its parent.
  if (stops & (1UL << origins[q])) != 0 {
    return
  }
  match b.ops[q] {
    Optional(x, stop, y, g) => {
      if !g {
        b.expand(origins, y, stops, p, out)
      }
      b.expand(origins, x, stops | (1UL << stop), p, out)
      if g {
        b.expand(origins, y, stops, p, out)
      }
    }
    Fork(x, y) => {
      b.expand(origins, x, stops, p, out)
      b.expand(origins, y, stops, p, out)
    }
    Branch(xs) =>
      for x in xs {
        b.expand(origins, x, stops, p, out)
      }
    Anchor(s, y) =>
      b.expand(
        origins,
        y,
        stops,
        { ..p, positions: p.positions & positions(s), },
        out,
      )
    Test(x, behind, positive, y) => {
      let mask = 1UL << x
      if behind {
        out.push({ ..p, pc: q, probe: true, })
      } else {
        b.expand(
          origins,
          x,
          0UL,
          { ..p, probe: true, scope: p.scope | bit, owner: bit, },
          out,
        )
      }
      let guarded = if behind {
        if positive {
          { ..p, past_yes: p.past_yes | mask, }
        } else {
          { ..p, past_no: p.past_no | mask, }
        }
      } else if positive {
        { ..p, yes: p.yes | mask, }
      } else {
        { ..p, no: p.no | mask, }
      }
      b.expand(origins, y, stops, guarded, out)
    }
    Read(_, _) | Accept => out.push({ ..p, pc: q, })
    _ => raise Reason("Unexpanded register")
  }
}

///|
priv struct Machine {
  origins : Array[Int32]
  ops : Array[Op]
  paths : Array[Array[Path]]
  symbols : Array[Symbol]
  past : UInt64
  rounds : Int32
  mut fuel : Int32
}

///|
/// Reverse determinization in either direction. Nested lookaheads have
/// acyclic dependencies, so each round resolves another nesting level.
fn Machine::success(
  m : Machine,
  sym : UInt64,
  tail : UInt64,
  prefix : UInt64,
  position : Int32,
  backward : Bool,
) -> UInt64 raise Failure {
  let mut wins = 1UL
  for i, op in m.ops {
    if op is Read(_, to) && (sym & (1UL << i)) != 0 && (tail & (1UL << to)) != 0 {
      wins = wins | (1UL << i)
    }
  }
  let mut head = 0UL
  for _ in 0..<=m.rounds {
    let mut next = 0UL
    for i, path in m.paths {
      let bit = 1UL << i
      if i != 0 && ((m.past & bit) != 0) != backward {
        continue
      }
      m.fuel -= path.length() + 1
      if m.fuel < 0 {
        raise Reason("DFA work limit")
      }
      if path.any(p => {
          !p.probe &&
          (wins & (1UL << p.pc)) != 0 &&
          p.enabled(head, prefix, position)
        }) {
        next = next | bit
      }
    }
    if head == next {
      break
    }
    head = next
    if backward {
      break
    }
  }
  head
}

///|
priv struct Contexts {
  prefixes : Array[Prefix]
  states : Array[(Int32, UInt64, Int32)]
  ids : Map[(Int32, UInt64, Int32), Int32]
  steps : Array[Array[(Int32, Int32)]]
}

///|
fn Contexts::intern(
  d : Contexts,
  key : (Int32, UInt64, Int32),
) -> Int32 raise Failure {
  if d.ids.get(key) is Some(id) {
    return id
  }
  let id = d.states.length()
  if id >= 256 {
    raise Reason("DFA limit")
  }
  d.ids[key] = id
  d.states.push(key)
  d.steps.push([])
  id
}

///|
#derive(Eq, Hash)
priv struct Prefix {
  left : Int32
  wins : Array[UInt64]
}

///|
/// For each possible next character kind, remember which backward
/// searches succeed. Earlier positions see the symbol just consumed.
fn Machine::prefix(
  m : Machine,
  sym : Symbol,
  tail : UInt64,
) -> Prefix raise Failure {
  let left = sym.kind
  let wins = []
  for right in 0..<4 {
    let mask = if m.past == 0 {
      1UL
    } else {
      m.success(sym.reads, tail, 0UL, position_bit(left, right), true)
    }
    wins.push(mask)
  }
  { left, wins, }
}

///|
/// First read prefixes forward for lookbehind. Reverse only compatible
/// prefix transitions while computing suffixes, starting at every possible EOF.
fn Machine::contexts(m : Machine) -> Contexts raise Failure {
  let track = m.past != 0 ||
    m.ops.any(op => op is Anchor(Start | LineStart | Word | NonWord, _))
  let initial = m.prefix({ reads: 0UL, kind: INPUT_EDGE, }, 0UL)
  let d = Contexts::{
    prefixes: [initial],
    states: [],
    ids: Map([]),
    steps: [],
  }
  let incoming : Array[Array[(Int32, Int32)]] = [[]]
  let ids : Map[Prefix, Int32] = Map([])
  for i = 0; i < d.prefixes.length(); i = i + 1 {
    let prefix = d.prefixes[i]
    let eof = m.success(
      0UL,
      0UL,
      prefix.wins[INPUT_EDGE],
      position_bit(prefix.left, INPUT_EDGE),
      false,
    )
    ignore(d.intern((i, eof, INPUT_EDGE)))
    for k, sym in m.symbols {
      let dest = if !track {
        0
      } else {
        let next = m.prefix(sym, prefix.wins[sym.kind])
        if !ids.contains(next) {
          if d.prefixes.length() >= 128 {
            raise Reason("Lookbehind DFA limit")
          }
          ids[next] = d.prefixes.length()
          d.prefixes.push(next)
          incoming.push([])
        }
        ids[next]
      }
      incoming[dest].push((i, k))
    }
  }
  for j = 0; j < d.states.length(); j = j + 1 {
    let (after, tail, _) = d.states[j]
    for (i, k) in incoming[after] {
      let sym = m.symbols[k]
      let prefix = d.prefixes[i]
      let head = m.success(
        sym.reads,
        tail,
        prefix.wins[sym.kind],
        position_bit(prefix.left, sym.kind),
        false,
      )
      let id = d.intern((i, head, sym.kind))
      d.steps[id].push((j, k))
    }
  }
  d
}
