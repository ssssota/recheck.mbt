///|
test "parser preserves source offsets across UTF-16 and code point modes" {
  let (tree, anchored, mode) = @syntax.parse("^😀a", "u")
  assert_true(anchored && mode.unicode)
  assert_true(
    tree is Seq([Boundary(Start), Located(_, 1, 3), Located(_, 3, 4)]),
  )
  let (legacy, _, _) = @syntax.parse("^😀a", "")
  assert_true(
    legacy
    is Seq(
      [Boundary(Start), Located(_, 1, 3), Located(_, 1, 3), Located(_, 3, 4)],
    ),
  )
}
