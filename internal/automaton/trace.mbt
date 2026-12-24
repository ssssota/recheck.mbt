///|
/// One bit per original NFA instruction, before register expansion.
pub struct Trace {
  locations : Map[Int32, (Int32, Int32)]
  hot : UInt64
  warm : UInt64
  cold : UInt64
}

///|
pub struct Evidence {
  mut trace : Trace?
  mut upper_bound : Complexity?
}

///|
pub fn Evidence::new() -> Evidence {
  { trace: None, upper_bound: None, }
}

///|
/// Preserve parallel edges for the complexity test, but associate every
/// source of an identical transition with each copy as in the Scala map.
fn merge_sources(graph : Array[Array[Edge]]) -> Unit {
  for row in graph {
    if row.length() < 2 {
      continue
    }
    let masks : Map[(Int32, Int32), UInt64] = Map([])
    for edge in row {
      let key = (edge.label, edge.dest)
      masks[key] = masks.get(key).unwrap_or(0UL) | edge.locations
    }
    if masks.length() != row.length() {
      for i, e in row {
        row[i] = { ..e, locations: masks[(e.label, e.dest)], }
      }
    }
  }
}

///|
priv struct Step {
  parent : Int32
  label : Int32
  hot : UInt64
  warm : UInt64
}

///|
fn root_step() -> Step {
  { parent: -1, label: -1, hot: 0UL, warm: 0UL, }
}

///|
/// The labels identify synchronized graph transitions, not input strings.
priv struct Loop {
  entry : Int32
  exit : Int32
  labels : Array[Int32]
  hot : UInt64
  warm : UInt64
}

///|
fn unwind(history : Array[Step], entry : Int32, exit : Int32) -> Loop {
  let labels = []
  let mut i = history.length() - 1
  let mut hot = 0UL
  let mut warm = 0UL
  while history[i].parent >= 0 {
    let step = history[i]
    labels.push(step.label)
    hot = hot | step.hot
    warm = warm | step.warm
    i = step.parent
  }
  { entry, exit, labels: labels.rev(), hot, warm, }
}

///|
fn route(
  graph : Array[Array[Edge]],
  starts : Array[Int32],
  goal : (Int32) -> Bool,
) -> Loop {
  let seen = Array::make(graph.length(), false)
  let queue = []
  let history = []
  for s in starts {
    seen[s] = true
    queue.push(s)
    history.push(root_step())
    if goal(s) {
      return unwind(history, s, s)
    }
  }
  for i = 0; i < queue.length(); i = i + 1 {
    for e in graph[queue[i]] {
      if seen[e.dest] {
        continue
      }
      seen[e.dest] = true
      queue.push(e.dest)
      history.push({ parent: i, label: e.label, hot: e.locations, warm: 0UL, })
      if goal(e.dest) {
        return unwind(history, starts[0], e.dest)
      }
    }
  }
  // An unreachable accepting state has no additional source locations.
  unwind([root_step()], starts[0], starts[0])
}

///|
priv struct ReplayPaths {
  graph : Array[Array[Edge]]
  mut cold : UInt64
  mut budget : Int32
}

///|
/// Follow all alternatives with the same labels, including paths that
/// fail before the last transition. Such paths may contribute cold spots.
fn ReplayPaths::follow(
  r : ReplayPaths,
  active : Array[Int32],
  labels : Array[Int32],
) -> Array[Int32] {
  let mut states = active
  for label in labels {
    let next : Map[Int32, Bool] = Map([])
    for q in states {
      for edge in r.graph[q] {
        r.budget -= 1
        if r.budget < 0 {
          return []
        }
        if edge.label == label {
          r.cold = r.cold | edge.locations
          next[edge.dest] = true
        }
      }
    }
    states = next.keys().to_array()
    if states.is_empty() {
      break
    }
  }
  states
}

///|
/// Close a synchronized loop over all numbers of traversals.
fn ReplayPaths::cycle(
  r : ReplayPaths,
  active : Array[Int32],
  labels : Array[Int32],
) -> Array[Int32] {
  let all : Map[Int32, Bool] = Map([])
  let mut front = active
  while !front.is_empty() {
    let next = r.follow(front, labels)
    front = next.filter(i => !all.contains(i))
    for i in front {
      all[i] = true
    }
  }
  all.keys().to_array()
}

///|
fn explain(
  graph : Graph,
  main : Graph,
  d : Contexts,
  roots : Int32,
  alphabet_size : Int32,
  proof : Array[Loop],
  locations : Map[Int32, (Int32, Int32)],
  product : Bool,
) -> Trace {
  let paths = ReplayPaths::{ graph: graph.edges, cold: 0UL, budget: 3000000, }
  let mut hot = 0UL
  let mut warm = 0UL
  let mut starts = Array::makei(roots, i => i)
  let mut active = starts
  for part in proof {
    let prefix = route(graph.edges, starts, q => q == part.entry)
    paths.cold = paths.cold | prefix.hot
    active = paths.follow(active, prefix.labels)
    active = paths.cycle(active, part.labels)
    hot = hot | part.hot
    warm = warm | part.warm
    starts = [part.exit]
  }
  if product {
    let tail = route(graph.edges, starts, q => graph.queue[q].0 < 0)
    paths.cold = paths.cold | tail.hot
    active = paths.follow(active, tail.labels)
  } else {
    // The suffix DFA was constructed breadth-first from end-of-input.
    // A shortest continuation always decreases the context number.
    let mut id = main.queue[starts[0]].1
    while d.states[id].2 != INPUT_EDGE {
      guard d.steps[id].get(0) is Some((j, k)) && j < id else { break }
      active = paths.follow(active, [j * alphabet_size + k])
      id = j
    }
  }
  { locations, hot, warm, cold: paths.cold, }
}
