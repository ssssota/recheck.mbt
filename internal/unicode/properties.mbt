///|
/// Build a flat index once. A large string match produces deeply nested
/// branches that overflow the native and Wasm release toolchains.
let unicode_index : Map[String, String] = {
  let index : Map[String, String] = Map([])
  for entry in unicode_entries {
    let (names, data) = entry
    for name in names.split(" ") {
      index[name.to_owned()] = data
    }
  }
  index
}

///|
fn unicode_data(key : String) -> String? {
  unicode_index.get(key)
}

///|
/// The generated table stores decimal code points, separated by commas
/// within a range or sequence and semicolons between entries.
fn numbers(s : StringView) -> Array[Int32] {
  let out = []
  let mut value = 0
  for c in s {
    if c == ',' {
      out.push(value)
      value = 0
    } else {
      value = value * 10 + c.to_int() - 48
    }
  }
  out.push(value)
  out
}

///|
fn decode_ranges(data : String) -> Array[(Int32, Int32)] {
  let out = []
  for item in data.split(";") {
    if !item.is_empty() {
      let ns = numbers(item)
      out.push((ns[0], ns[1]))
    }
  }
  out
}

///|
let simple_folds : Map[Int32, Int32] = {
  let table : Map[Int32, Int32] = Map([])
  for (a, b) in decode_ranges(unicode_data("#fold").unwrap()) {
    table[a] = b
  }
  table
}

///|
pub fn fold(code : Int32) -> Int32 {
  simple_folds.get(code).unwrap_or(code)
}

///|
pub fn folds() -> Iter2[Int32, Int32] {
  simple_folds.iter2()
}

///|
pub fn property_ranges(name : String) -> Array[(Int32, Int32)]? {
  property_data(name).map(decode_ranges)
}

///|
fn property_data(name : String) -> String? {
  match name.split_once("=") {
    Some((key, v)) =>
      match key {
        "General_Category" | "gc" => unicode_data("gc:" + v.to_owned())
        "Script" | "sc" => unicode_data("sc:" + v.to_owned())
        "Script_Extensions" | "scx" => unicode_data("scx:" + v.to_owned())
        _ => None
      }
    None =>
      match unicode_data(name) {
        Some(data) => Some(data)
        None => unicode_data("gc:" + name)
      }
  }
}

///|
pub fn string_property(
  name : String,
) -> (Array[(Int32, Int32)], Array[Array[Int32]])? {
  let names = if name == "RGI_Emoji" {
    [
      "Basic_Emoji", "Emoji_Keycap_Sequence", "RGI_Emoji_Modifier_Sequence", "RGI_Emoji_Flag_Sequence",
      "RGI_Emoji_Tag_Sequence", "RGI_Emoji_ZWJ_Sequence",
    ]
  } else {
    [name]
  }
  let strings = []
  let chars = []
  for part in names {
    guard unicode_data("str:" + part) is Some(data) else { return None }
    if unicode_data("cp:" + part) is Some(rs) {
      chars.append(decode_ranges(rs))
    }
    for item in data.split(";") {
      strings.push(numbers(item))
    }
  }
  Some((chars, strings))
}
