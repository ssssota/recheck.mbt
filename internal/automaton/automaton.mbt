///|
using @syntax {
  type Assertion,
  type Charset,
  type Expr,
  type Mode,
  type Failure,
  word_ranges,
  line_ranges,
}

///|
priv enum Op {
  Read(Charset, Int32)
  Fork(Int32, Int32)
  Optional(Int32, Int32, Int32, Bool)
  Test(Int32, Bool, Bool, Int32)
  Anchor(Assertion, Int32)
  Save(Int32, Bool, Int32)
  Reset(Array[Int32], Int32)
  Replay(Int32, Int32)
  Branch(Array[Int32])
  Accept
}

///|
priv struct Builder {
  locations : Map[Int32, (Int32, Int32)]
  ops : Array[Op]
  mut fuel : Int32
  mut registers : Bool
  mut backwards : Bool
  mut past : UInt64
}

///|
fn Builder::emit(b : Builder, op : Op) -> Int32 raise Failure {
  if b.ops.length() >= 64 {
    raise NfaLimit("NFA limit")
  }
  if b.backwards {
    b.past = b.past | (1UL << b.ops.length())
  }
  b.ops.push(op)
  b.ops.length() - 1
}

///|
fn Builder::iteration(
  b : Builder,
  x : Expr,
  next : Int32,
  ids : Array[Int32],
) -> Int32 raise Failure {
  let q = b.build(x, next)
  if ids.is_empty() {
    q
  } else {
    b.emit(Reset(ids, q))
  }
}

///|
fn Builder::build(b : Builder, e : Expr, next : Int32) -> Int32 raise Failure {
  b.fuel -= 1
  if b.fuel < 0 {
    raise Reason("Expansion limit")
  }
  let mut q = next
  match e {
    Located(x, s, t) => {
      let first = b.ops.length()
      q = b.build(x, next)
      for i in first..<b.ops.length() {
        b.locations[i] = (s, t)
      }
    }
    LargeStringSet => raise NfaLimit("String property exceeds NFA limit")
    Named(_) => raise Reason("Unresolved reference")
    Backref(id) => {
      b.registers = true
      q = b.emit(Replay(id, next))
    }
    Capture(id, x) => {
      b.registers = true
      let body = b.build(x, b.emit(Save(id, false, next)))
      q = b.emit(Save(id, true, body))
    }
    Boundary(start) => q = b.emit(Anchor(start, next))
    Look(x, behind, positive) => {
      if b.backwards {
        raise Reason("Nested assertion in lookbehind")
      }
      let exported = []
      x.captures(exported)
      if !exported.is_empty() {
        raise Reason("Capture exported from assertion")
      }
      b.backwards = behind
      let entry = b.build(x, 0)
      b.backwards = false
      q = b.emit(Test(entry, behind, positive, next))
    }
    Atom(cs) => q = b.emit(Read(cs, next))
    Seq(xs) =>
      if b.backwards {
        for x in xs {
          q = b.build(x, q)
        }
      } else {
        for x in xs.rev_iter() {
          q = b.build(x, q)
        }
      }
    Alt(xs) => {
      q = b.build(xs[xs.length() - 1], next)
      for i = xs.length() - 2; i >= 0; i = i - 1 {
        q = b.emit(Fork(b.build(xs[i], next), q))
      }
    }
    Repeat(x, lo, hi, greedy) => {
      let ids = []
      x.captures(ids)
      match hi {
        None => {
          q = b.emit(Accept)
          let entry = b.iteration(x, q, ids)
          // Specialization can change the register state on an empty
          // iteration. Guard the original loop PC across all its copies.
          b.ops[q] = Optional(entry, q, next, greedy)
        }
        Some(n) =>
          for _ in lo..<n {
            let entry = b.iteration(x, q, ids)
            q = b.emit(Optional(entry, q, next, greedy))
          }
      }
      for _ in 0..<lo {
        q = b.iteration(x, q, ids)
      }
    }
  }
  q
}

///|
priv struct Edge {
  locations : UInt64
  label : Int32
  dest : Int32
}

///|
priv struct Graph {
  edges : Array[Array[Edge]]
  ids : Map[(Int32, Int32), Int32]
  queue : Array[(Int32, Int32)]
}

///|
fn Graph::intern(g : Graph, key : (Int32, Int32)) -> Int32 raise Failure {
  if g.ids.get(key) is Some(i) {
    return i
  }
  let i = g.queue.length()
  if i >= 2048 {
    raise Reason("Lookahead graph limit")
  }
  g.ids[key] = i
  g.queue.push(key)
  g.edges.push([])
  i
}

///|
/// A symbol includes the character kind observed by zero-width assertions.
#derive(Eq, Hash)
priv struct Symbol {
  reads : UInt64
  kind : Int32
}

///|
/// Membership is constant between successive interval endpoints.
fn alphabet(ops : Array[Op], mode : Mode) -> Array[Symbol] {
  let points : Map[Int32, Bool] = { 0: true }
  let words = ops.any(op => op is Anchor(Word | NonWord, _))
  let lines = ops.any(op => op is Anchor(LineStart | LineEnd, _))
  let word = Charset::{ ranges: mode.closure(word_ranges()), inverted: false, }
  let line = Charset::{ ranges: line_ranges(), inverted: false, }
  if words {
    for (a, b) in word.ranges {
      points[a] = true
      points[b + 1] = true
    }
  }
  if lines {
    for (a, b) in line.ranges {
      points[a] = true
      points[b + 1] = true
    }
  }
  for op in ops {
    if op is Read(cs, _) {
      for (a, b) in cs.ranges {
        points[a] = true
        if b < mode.max_char() {
          points[b + 1] = true
        }
      }
    }
  }
  let symbols : Map[Symbol, Bool] = Map([])
  for c, _ in points {
    let mut mask = 0UL
    for i, op in ops {
      if op is Read(cs, _) && cs.has(c) {
        mask = mask | (1UL << i)
      }
    }
    let kind = if words && word.has(c) {
      WORD_CHAR
    } else if lines && line.has(c) {
      LINE_BREAK
    } else {
      OTHER_CHAR
    }
    symbols[{ reads: mask, kind, }] = true
  }
  symbols.keys().to_array()
}

///|
fn builder() -> Builder {
  {
    ops: [Accept],
    locations: Map([]),
    fuel: 50000,
    registers: false,
    backwards: false,
    past: 0UL,
  }
}

///|
fn compile(
  tree : Expr,
  anchored : Bool,
  mode : Mode,
  info : Evidence?,
) -> Complexity raise Failure {
  let raw = builder()
  let xs : Array[Expr] = []
  if !anchored {
    xs.push(Repeat(Atom({ ranges: [], inverted: true, }), 0, None, false))
  }
  xs.push(tree)
  let root = raw.build(Seq(xs), 0)
  let (b, start, origins) = if raw.registers {
    let e = Expansion::{
      source: raw.ops,
      past: raw.past,
      result: builder(),
      memo: Map([]),
      origins: [0],
      mode,
    }
    let start = e.specialize(root, [])
    for i, pc in e.origins {
      if (raw.past & (1UL << pc)) != 0 {
        e.result.past = e.result.past | (1UL << i)
      }
    }
    (e.result, start, e.origins)
  } else {
    (raw, root, Array::makei(raw.ops.length(), i => i))
  }
  let paths = []
  let mut rounds = 0
  for i, op in b.ops {
    if op is Test(_, false, _, _) {
      rounds += 1
    }
    let out = []
    b.expand(
      origins,
      i,
      0UL,
      {
        pc: 0,
        yes: 0UL,
        no: 0UL,
        past_yes: 0UL,
        past_no: 0UL,
        positions: 0xffff,
        probe: false,
        scope: 0UL,
        owner: 0UL,
      },
      out,
    )
    paths.push(out)
  }
  let m = Machine::{
    origins,
    ops: b.ops,
    paths,
    symbols: alphabet(b.ops, mode),
    past: b.past,
    rounds,
    fuel: 2000000,
  }
  let d = m.contexts()
  let g = Graph::{ edges: [], ids: Map([]), queue: [], }
  let attempts = []
  for j, state in d.states {
    if state.0 == 0 {
      ignore(g.intern((start, j)))
    }
  }
  let roots = g.queue.length()
  for i = 0; i < g.queue.length(); i = i + 1 {
    let (q, id) = g.queue[i]
    let (pre, head, right) = d.states[id]
    let last = right == INPUT_EDGE
    let prefix = d.prefixes[pre].wins[right]
    let position = position_bit(d.prefixes[pre].left, right)
    let steps = if last { [(-1, -1)] } else { d.steps[id] }
    for (j, k) in steps {
      let sym = if last { 0UL } else { m.symbols[k].reads }
      let label = j * m.symbols.length() + k
      let mut done = 0UL
      for path in paths[q] {
        m.fuel -= 1
        if m.fuel < 0 {
          raise Reason("Graph work limit")
        }
        if (path.scope & done) != 0 || !path.enabled(head, prefix, position) {
          continue
        }
        match b.ops[path.pc] {
          Accept => ()
          Test(entry, true, _, _) => {
            attempts.push((i, entry, label, j))
            continue
          }
          Read(_, to) => {
            if (sym & (1UL << path.pc)) == 0 {
              continue
            }
            g.edges[i].push({
              label,
              dest: g.intern((to, j)),
              locations: 1UL << origins[path.pc],
            })
            if (d.states[j].1 & (1UL << to)) == 0 {
              continue
            }
          }
          _ => continue
        }
        if !path.probe {
          break
        }
        done = done | path.owner
      }
    }
  }
  let proof = info.map(_ => [])
  let main = classify(g.edges, proof)
  if !attempts.is_empty() && !(main is Exponential) {
    let other = info.map(_ => [])
    let (result, product) = m.behind_cost(g, d, attempts, main, other)
    if result != main {
      if info is Some(details) &&
        other is Some(chain) &&
        result is (Polynomial(_) | Exponential) {
        details.trace = Some(
          explain(
            product,
            g,
            d,
            roots,
            m.symbols.length(),
            chain,
            raw.locations,
            true,
          ),
        )
      }
      return result
    }
  }
  if info is Some(details) && proof is Some(chain) && !chain.is_empty() {
    details.trace = Some(
      explain(g, g, d, roots, m.symbols.length(), chain, raw.locations, false),
    )
  }
  main
}
