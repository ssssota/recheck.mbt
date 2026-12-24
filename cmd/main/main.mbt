///|
fn main {
  match @env.args() {
    [_, "--explain", source] => explain(source, "")
    [_, "--explain", source, flags] => explain(source, flags)
    [_, "--details", source] =>
      println(ToJson::to_json(@recheck.check_detailed(source)).stringify())
    [_, "--details", source, flags] =>
      println(
        ToJson::to_json(@recheck.check_detailed(source, flags~)).stringify(),
      )
    [_, source] => println(ToJson::to_json(@recheck.check(source)).stringify())
    [_, source, flags] =>
      println(ToJson::to_json(@recheck.check(source, flags~)).stringify())
    _ => println("Usage: recheck [--details | --explain] PATTERN [FLAGS]")
  }
}

///|
fn explain(source : String, flags : String) -> Unit {
  let report = @recheck.check_detailed(source, flags~)
  println(report.format(color=@env.get_env_var("NO_COLOR") is None))
}
