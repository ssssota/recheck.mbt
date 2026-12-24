///|
/// Pair each forward path reaching an assertion with a backward run from
/// that position. Build the inner pairs backwards from actual attempts.
/// A completed run reads the remaining suffix exactly once.
fn Machine::behind_cost(
  m : Machine,
  g : Graph,
  d : Contexts,
  attempts : Array[(Int32, Int32, Int32, Int32)],
  main : Complexity,
  proof : Array[Loop]?,
) -> (Complexity, Graph) raise Failure {
  let incoming : Array[Array[Edge]] = Array::makei(g.edges.length(), _ => [])
  let product = Graph::{ edges: [], ids: Map([]), queue: [], }
  for i, edges in g.edges {
    ignore(product.intern((i, -1)))
    for e in edges {
      incoming[e.dest].push({ ..e, dest: i, })
    }
    product.edges[i].append(edges)
  }
  let base = g.edges.length()
  for (i, entry, label, j) in attempts {
    if incoming[i].is_empty() {
      continue
    }
    let x = product.intern((i, entry))
    let y = product.intern((-1, j))
    product.edges[x].push({ label, dest: y, locations: 0UL, })
  }
  for id = base; id < product.queue.length(); id = id + 1 {
    let (i, q) = product.queue[id]
    if i < 0 {
      if q >= 0 {
        for (j, k) in d.steps[q] {
          product.edges[id].push({
            locations: 0UL,
            label: j * m.symbols.length() + k,
            dest: product.intern((-1, j)),
          })
        }
      }
      continue
    }
    let (pre, _, right) = d.states[g.queue[i].1]
    let position = position_bit(d.prefixes[pre].left, right)
    for e in incoming[i] {
      let sym = m.symbols[e.label % m.symbols.length()]
      let earlier = d.states[g.queue[e.dest].1].0
      for p in m.paths[q] {
        m.fuel -= 1
        if m.fuel < 0 {
          raise Reason("Lookbehind product limit")
        }
        if !p.enabled(0UL, 0UL, position) {
          continue
        }
        if p.pc == 0 {
          break
        }
        if m.ops[p.pc] is Read(_, to) && (sym.reads & (1UL << p.pc)) != 0 {
          let edge = Edge::{
            label: e.label,
            dest: id,
            locations: e.locations | (1UL << m.origins[p.pc]),
          }
          product.edges[e.dest].push(edge)
          let from = product.intern((e.dest, to))
          product.edges[from].push(edge)
          if (d.prefixes[earlier].wins[sym.kind] & (1UL << to)) != 0 {
            break
          }
        }
      }
    }
  }
  // Exclude pairs with no incoming path from the original machine.
  let live = Array::make(product.edges.length(), false)
  let queue = Array::makei(base, i => i)
  for i = 0; i < queue.length(); i = i + 1 {
    for e in product.edges[queue[i]] {
      if e.dest >= base && !live[e.dest] {
        live[e.dest] = true
        queue.push(e.dest)
      }
    }
  }
  for i in base..<live.length() {
    if !live[i] {
      product.edges[i] = []
    }
  }
  // The product counts completed paths rather than all prefixes.
  let result = match classify(product.edges, proof) {
    Exponential => Exponential
    Polynomial(n) if n > 2 =>
      match main {
        Polynomial(k) => Polynomial(k.max(n - 1))
        _ => Polynomial(n - 1)
      }
    Polynomial(_) if main is Constant => Linear
    _ => main
  }
  (result, product)
}
