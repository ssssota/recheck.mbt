///|
test "property aliases and simple fold lookup" {
  assert_eq(@unicode.property_ranges("ASCII"), Some([(0, 127)]))
  let greek = @unicode.property_ranges("sc=Grek")
  assert_true(greek is Some(rs) && !rs.is_empty())
  assert_eq(greek, @unicode.property_ranges("Script=Greek"))
  assert_eq(@unicode.fold('ς'.to_int()), 'σ'.to_int())
  assert_eq(@unicode.fold('σ'.to_int()), 'σ'.to_int())
}
