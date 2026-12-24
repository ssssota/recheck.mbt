///|
pub enum Assertion {
  Start
  End
  LineStart
  LineEnd
  Word
  NonWord
}

///|
pub fn word_ranges() -> Array[(Int32, Int32)] {
  [(48, 57), (65, 90), (95, 95), (97, 122)]
}

///|
pub fn line_ranges() -> Array[(Int32, Int32)] {
  [(10, 10), (13, 13), (8232, 8233)]
}
