///|
/// Register keys are immutable. Each entry holds a group number, whether
/// it is open, and the UTF-16 units accumulated by that group.
priv struct Expansion {
  source : Array[Op]
  past : UInt64
  result : Builder
  memo : Map[(Int32, Array[(Int32, Bool, Array[Int32])]), Int32]
  origins : Array[Int32]
  mode : Mode
}

///|
fn Expansion::reserve(e : Expansion, pc : Int32) -> Int32 raise Failure {
  e.origins.push(pc)
  e.result.emit(Accept)
}

///|
fn record(
  regs : Array[(Int32, Bool, Array[Int32])],
  c : Int32,
) -> Array[(Int32, Bool, Array[Int32])] {
  regs.map(r => if r.1 { (r.0, true, r.2 + [c]) } else { r })
}

///|
fn Expansion::literal(e : Expansion, c : Int32, to : Int32) -> Op {
  Read({ ranges: e.mode.closure([(c, c)]), inverted: false, }, to)
}

///|
fn Expansion::needed(
  e : Expansion,
  pc : Int32,
  id : Int32,
  seen : Map[Int32, Bool],
) -> Bool {
  if seen.contains(pc) {
    return false
  }
  seen[pc] = true
  match e.source[pc] {
    Save(i, true, _) if i == id => false
    Reset(ids, _) if ids.contains(id) => false
    Replay(i, _) if i == id => true
    Test(x, _, _, y) | Fork(x, y) | Optional(x, _, y, _) =>
      e.needed(x, id, seen) || e.needed(y, id, seen)
    Read(_, to)
    | Anchor(_, to)
    | Replay(_, to)
    | Save(_, _, to)
    | Reset(_, to) => e.needed(to, id, seen)
    _ => false
  }
}

///|
fn Expansion::specialize(
  e : Expansion,
  pc : Int32,
  incoming : Array[(Int32, Bool, Array[Int32])],
) -> Int32 raise Failure {
  if pc == 0 {
    return 0
  }
  // Merge equivalent continuations once no later read can see a value.
  let regs = incoming.filter(r => r.1 || e.needed(pc, r.0, Map([])))
  if e.source[pc] is Save(id, false, to) &&
    !e.source.any(op => op is Optional(_, stop, _, _) && stop == pc) {
    let closed = regs.map(r => if r.0 == id { (id, false, r.2) } else { r })
    return e.specialize(to, closed)
  }
  let key = (pc, regs)
  if e.memo.get(key) is Some(q) {
    return q
  }
  let q = e.reserve(pc)
  e.memo[key] = q
  let op : Op = match e.source[pc] {
    Save(id, false, to) =>
      Branch([
        e.specialize(
          to,
          regs.map(r => if r.0 == id { (id, false, r.2) } else { r }),
        ),
      ])
    Save(id, true, to) => {
      let updated = regs.filter(r => r.0 != id)
      updated.push((id, true, []))
      Branch([e.specialize(to, updated)])
    }
    Reset(ids, to) =>
      Branch([e.specialize(to, regs.filter(r => !ids.contains(r.0)))])
    Replay(id, to) => {
      let value = match regs.filter(r => r.0 == id && !r.1).get(0) {
        Some(r) =>
          if (e.past & (1UL << pc)) != 0 {
            r.2.rev_iter().to_array()
          } else {
            r.2
          }
        None => []
      }
      let mut updated = regs
      if regs.any(r => r.1 && r.2.length() + value.length() > 64) {
        raise Reason("Capture length limit")
      }
      for c in value {
        updated = record(updated, c)
      }
      let mut target = e.specialize(to, updated)
      for i = value.length() - 1; i > 0; i = i - 1 {
        let extra = e.reserve(pc)
        e.result.ops[extra] = e.literal(value[i], target)
        target = extra
      }
      if value.is_empty() {
        Branch([target])
      } else {
        e.literal(value[0], target)
      }
    }
    Read(cs, to) if regs.any(r => r.1) => {
      if cs.inverted {
        raise Reason("Capture alphabet limit")
      }
      let seen : Map[Int32, Bool] = Map([])
      let choices = []
      for (lo, hi) in cs.ranges {
        if hi - lo >= 64 {
          raise Reason("Capture alphabet limit")
        }
        for n in lo..<=hi {
          let c = e.mode.canonical(n)
          if seen.contains(c) {
            continue
          }
          seen[c] = true
          let target = e.specialize(to, record(regs, c))
          let v = e.reserve(pc)
          e.result.ops[v] = e.literal(c, target)
          choices.push(v)
        }
      }
      Branch(choices)
    }
    Read(cs, to) => Read(cs, e.specialize(to, regs))
    Fork(x, y) => Fork(e.specialize(x, regs), e.specialize(y, regs))
    Optional(x, stop, y, g) =>
      Optional(e.specialize(x, regs), stop, e.specialize(y, regs), g)
    Anchor(s, to) => Anchor(s, e.specialize(to, regs))
    Test(x, b, s, to) => {
      // Assertion reads must not append to an enclosing capture.
      let visible = regs.filter(r => !r.1)
      Test(e.specialize(x, visible), b, s, e.specialize(to, regs))
    }
    Accept | Branch(_) => raise Reason("Invalid register instruction")
  }
  e.result.ops[q] = op
  q
}

///|
/// As in the Scala simplified automaton, allow a replay to match any
/// string in the group language, or empty for an unset capture. Force
/// failure at the end so an approximate success never prunes real work.
priv struct Bound {
  bodies : Map[Int32, Expr]
  mut fuel : Int32
}

///|
fn Bound::collect(b : Bound, e : Expr) -> Unit {
  match e {
    Capture(id, x) => {
      b.bodies[id] = x
      b.collect(x)
    }
    Seq(xs) | Alt(xs) =>
      for x in xs {
        b.collect(x)
      }
    Repeat(x, _, _, _) | Look(x, _, _) => b.collect(x)
    _ => ()
  }
}

///|
fn impossible() -> Expr {
  Atom({ ranges: [], inverted: false, })
}

///|
fn Bound::copy(b : Bound, e : Expr, stack : Array[Int32]) -> Expr raise Failure {
  b.fuel -= 1
  if b.fuel < 0 || stack.length() > 16 {
    raise Reason("Reference expansion limit")
  }
  match e {
    Located(x, s, t) => Located(b.copy(x, stack), s, t)
    Capture(_, x) => b.copy(x, stack)
    Backref(id) => {
      if stack.contains(id) {
        raise Reason("Recursive reference")
      }
      Alt([b.copy(b.bodies[id], stack + [id]), Seq([])])
    }
    Seq(xs) => Seq(xs.map(x => b.copy(x, stack)))
    Alt(xs) => Alt(xs.map(x => b.copy(x, stack)))
    Repeat(x, l, h, g) => Repeat(b.copy(x, stack), l, h, g)
    Boundary(_) => Seq([])
    Look(_, true, _) => raise Reason("Lookbehind with back-reference")
    Look(x, false, _) =>
      if stack.is_empty() {
        Alt([Seq([b.copy(x, stack), impossible()]), Seq([])])
      } else {
        Seq([])
      }
    _ => e
  }
}

///|
pub fn analyze(
  tree : Expr,
  anchored : Bool,
  mode : Mode,
  info : Evidence?,
) -> Complexity raise Failure {
  compile(tree, anchored, mode, info) catch {
    // Even a large finite dictionary costs bounded work per starting
    // position when no subexpression can repeat without a limit.
    NfaLimit(_) if tree.bounded() => {
      let result : Complexity = if anchored { Constant } else { Linear }
      if info is Some(d) {
        d.upper_bound = Some(result)
      }
      result
    }
    err => {
      let b = Bound::{ bodies: Map([]), fuel: 1024, }
      b.collect(tree)
      if b.bodies.is_empty() {
        raise err
      }
      let upper : Expr = Seq([b.copy(tree, []), impossible()])
      let bound = compile(upper, anchored, mode, info)
      if info is Some(d) {
        d.upper_bound = Some(bound)
      }
      match bound {
        Constant => Constant
        Linear => Linear
        // An ambiguous path through a copy may violate capture equality.
        _ => raise Reason("Inconclusive back-reference upper bound")
      }
    }
  }
}
