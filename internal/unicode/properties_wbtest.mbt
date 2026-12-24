///|
test "every generated Unicode alias resolves to its original data" {
  let mut count = 0
  for (names, data) in unicode_entries {
    for name in names.split(" ") {
      assert_false(name.is_empty())
      assert_eq(unicode_data(name.to_owned()), Some(data))
      count += 1
    }
  }
  assert_eq(unicode_index.length(), count)
}
