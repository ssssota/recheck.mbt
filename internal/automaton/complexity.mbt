///|
#derive(Eq)
pub enum Complexity {
  Constant
  Linear
  Polynomial(Int32)
  Exponential
}

///|
priv struct Analysis {
  explain : Bool
  graph : Array[Array[Edge]]
  reach : Array[Array[Bool]]
  mut budget : Int32
}

///|
fn Analysis::step(a : Analysis) -> Unit raise Failure {
  a.budget -= 1
  if a.budget < 0 {
    raise Reason("Product graph work limit")
  }
}

///|
/// EDA: two distinct runs read the same word and return to p.
/// Start at their first divergence, including parallel edges.
fn Analysis::eda(a : Analysis, p : Int32) -> Loop? raise Failure {
  let seen : Map[(Int32, Int32), Bool] = Map([])
  let queue = [(p, p)]
  let history = [root_step()]
  for i = 0; i < queue.length(); i = i + 1 {
    let (x, y) = queue[i]
    for j, u in a.graph[x] {
      if !a.reach[u.dest][p] {
        continue
      }
      for k, v in a.graph[y] {
        a.step()
        if (i == 0 && j >= k) || u.label != v.label || !a.reach[v.dest][p] {
          continue
        }
        let pair = (u.dest, v.dest)
        if !seen.contains(pair) {
          if a.explain {
            history.push({
              parent: i,
              label: u.label,
              hot: u.locations | v.locations,
              warm: 0UL,
            })
          }
          if u.dest == v.dest {
            let result = unwind(history, p, p)
            if a.explain && u.dest != p {
              let back = route(a.graph, [u.dest], x => x == p)
              result.labels.append(back.labels)
              return Some({ ..result, hot: result.hot | back.hot, })
            }
            return Some(result)
          }
          seen[pair] = true
          queue.push(pair)
        }
      }
    }
  }
  None
}

///|
/// IDA: synchronized paths p -> p, p -> q and q -> q.
/// Only the middle path can leave its starting component.
fn Analysis::ida(a : Analysis, p : Int32, q : Int32) -> Loop? raise Failure {
  let seen : Map[(Int32, Int32, Int32), Bool] = Map([])
  let queue = [(p, p, q)]
  let history = [root_step()]
  for i = 0; i < queue.length(); i = i + 1 {
    let (x, y, z) = queue[i]
    // On ties prefer transitions to later suffix contexts, so that
    // a partially matched continuation can also contribute cold spans.
    for u in a.graph[x].rev_iter() {
      if !a.reach[u.dest][p] {
        continue
      }
      for v in a.graph[y] {
        a.step()
        if u.label != v.label || !a.reach[v.dest][q] {
          continue
        }
        for w in a.graph[z] {
          a.step()
          if u.label != w.label || !a.reach[w.dest][q] {
            continue
          }
          let triple = (u.dest, v.dest, w.dest)
          if !seen.contains(triple) {
            if a.explain {
              history.push({
                parent: i,
                label: u.label,
                hot: u.locations | w.locations,
                warm: v.locations,
              })
            }
            if triple == (p, q, q) {
              return Some(unwind(history, p, q))
            }
            seen[triple] = true
            queue.push(triple)
          }
        }
      }
    }
  }
  None
}

///|
/// Reachability excludes zero-length paths so the diagonal detects cycles.
/// Process cyclic components in topological order to count the longest IDA chain.
fn classify(
  graph : Array[Array[Edge]],
  proof : Array[Loop]?,
) -> Complexity raise Failure {
  if proof is Some(_) {
    merge_sources(graph)
  }
  let n = graph.length()
  let reach = Array::makei(n, _ => Array::make(n, false))
  let a = Analysis::{
    graph,
    reach,
    budget: 3000000,
    explain: proof is Some(_),
  }
  let cycles = []
  for p in 0..<n {
    let queue = [p]
    for i = 0; i < queue.length(); i = i + 1 {
      for e in graph[queue[i]] {
        a.step()
        if !reach[p][e.dest] {
          reach[p][e.dest] = true
          queue.push(e.dest)
        }
      }
    }
    if reach[p][p] {
      cycles.push(p)
    }
  }
  if cycles.is_empty() {
    return Constant
  }
  let components : Array[Array[Int32]] = []
  for p in cycles {
    if a.eda(p) is Some(found) {
      if proof is Some(xs) {
        xs.push(found)
      }
      return Exponential
    }
    if components.any(xs => reach[xs[0]][p] && reach[p][xs[0]]) {
      continue
    }
    components.push(cycles.filter(q => reach[q][p] && reach[p][q]))
  }
  let counts = reach.map(row => row.filter(b => b).length())
  components.sort_by((x, y) => counts[y[0]].compare(counts[x[0]]))
  let degree = Array::make(components.length(), 1)
  let chains : Array[Array[Loop]] = Array::makei(components.length(), _ => [])
  let mut best = 1
  let mut last = 0
  for i, xs in components {
    for j = i + 1; j < components.length(); j = j + 1 {
      let ys = components[j]
      if !reach[xs[0]][ys[0]] || degree[j] > degree[i] {
        continue
      }
      degree[j] = degree[i]
      chains[j] = chains[i]
      for p in xs {
        for q in ys {
          if a.ida(p, q) is Some(found) {
            degree[j] += 1
            if a.explain {
              chains[j] = chains[i] + [found]
            }
            if degree[j] > best {
              best = degree[j]
              last = j
            }
            break
          }
        }
        if degree[j] > degree[i] {
          break
        }
      }
    }
  }
  if best == 1 {
    Linear
  } else {
    if proof is Some(xs) {
      xs.append(chains[last])
    }
    Polynomial(best)
  }
}
