///|
pub(all) struct Charset {
  ranges : Array[(Int32, Int32)]
  inverted : Bool
}

///|
pub fn Charset::has(self : Charset, c : Int32) -> Bool {
  let mut lo = 0
  let mut hi = self.ranges.length()
  while lo < hi {
    let mid = (lo + hi) / 2
    let (a, b) = self.ranges[mid]
    if c < a {
      hi = mid
    } else if c > b {
      lo = mid + 1
    } else {
      return !self.inverted
    }
  }
  self.inverted
}

///|
pub(all) enum Expr {
  Located(Expr, Int32, Int32)
  LargeStringSet
  Atom(Charset)
  Seq(Array[Expr])
  Alt(Array[Expr])
  Repeat(Expr, Int32, Int32?, Bool)
  Capture(Int32, Expr)
  Backref(Int32)
  Named(String)
  Look(Expr, Bool, Bool)
  Boundary(Assertion)
}

///|
pub struct Mode {
  fold : Bool
  unicode : Bool
  sets : Bool
}

///|
pub fn Mode::max_char(mode : Mode) -> Int32 {
  if mode.unicode {
    0x10ffff
  } else {
    0xffff
  }
}

///|
pub fn Expr::captures(e : Expr, ids : Array[Int32]) -> Unit {
  match e {
    Capture(i, x) => {
      ids.push(i)
      x.captures(ids)
    }
    Alt(xs) | Seq(xs) =>
      for x in xs {
        x.captures(ids)
      }
    Repeat(x, _, _, _) => x.captures(ids)
    _ => ()
  }
}

///|
pub fn Expr::bounded(e : Expr) -> Bool {
  match e {
    Repeat(x, _, hi, _) => hi != None && x.bounded()
    Seq(xs) | Alt(xs) => xs.all(x => x.bounded())
    Capture(_, x) | Look(x, _, _) => x.bounded()
    _ => true
  }
}

///|
pub(all) suberror Failure {
  Reason(String)
  UnsupportedSyntax(String)
  NfaLimit(String)
}
