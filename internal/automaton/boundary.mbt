///|
const INPUT_EDGE = 0

///|
const OTHER_CHAR = 1

///|
const WORD_CHAR = 2

///|
const LINE_BREAK = 3

///|
/// One bit per pair of neighboring character kinds, in input order.
/// The same table applies when matching a lookbehind in reverse.
fn position_bit(left : Int32, right : Int32) -> Int32 {
  1 << (4 * left + right)
}

///|
fn positions(a : Assertion) -> Int32 {
  let mut mask = 0
  for left in 0..<4 {
    for right in 0..<4 {
      let ok = match a {
        Start => left == INPUT_EDGE
        End => right == INPUT_EDGE
        LineStart => left == INPUT_EDGE || left == LINE_BREAK
        LineEnd => right == INPUT_EDGE || right == LINE_BREAK
        Word => (left == WORD_CHAR) != (right == WORD_CHAR)
        NonWord => (left == WORD_CHAR) == (right == WORD_CHAR)
      }
      if ok {
        mask = mask | position_bit(left, right)
      }
    }
  }
  mask
}
