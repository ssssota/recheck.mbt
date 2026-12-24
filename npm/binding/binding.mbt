///|
#export_name("checkJson")
pub fn check_json(source : String, flags : String) -> String {
  ToJson::to_json(@recheck.check_detailed(source, flags~)).stringify()
}
