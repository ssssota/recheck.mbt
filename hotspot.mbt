///|
#derive(Eq, Debug)
pub(all) enum Temperature {
  Hot
  Warm
  Cold
}

///|
/// Source offsets are UTF-16 code units, including under u and v.
/// The end of the range is exclusive.
#derive(Eq, Debug)
pub struct Spot {
  start : Int32
  end : Int32
  temperature : Temperature
}

///|
#derive(Eq, Debug)
pub struct Hotspot {
  spots : Array[Spot]
}

///|
/// Highlight a pattern using the background colors of the Scala checker.
/// If the ranges do not fit the supplied string, return it unchanged.
pub fn Hotspot::highlight(self : Hotspot, source : String) -> String {
  let buf = StringBuilder()
  let mut i = 0
  for spot in self.spots {
    let s = spot.start
    let t = spot.end
    if s < i || s >= t || t > source.length() {
      return source
    }
    for k in [s, t] {
      if k > 0 &&
        k < source.length() &&
        source.at(k).to_int() is (0xdc00..<=0xdfff) &&
        source.at(k - 1).to_int() is (0xd800..<=0xdbff) {
        return source
      }
    }
    buf.write_stringview(source[i:s])
    buf.write_string(
      match spot.temperature {
        Hot => "\u{1b}[41m"
        Warm => "\u{1b}[42m"
        Cold => "\u{1b}[44m"
      },
    )
    buf.write_stringview(source[s:t])
    buf.write_string("\u{1b}[0m")
    i = t
  }
  buf.write_stringview(source[i:])
  buf.to_string()
}

///|
/// Each bit indexes an instruction before register expansion. Multiple
/// copies of the same atom share a source range. The hottest copy wins.
fn squash(trace : @automaton.Trace?) -> Hotspot {
  guard trace is Some({ locations, hot, warm, cold, }) else {
    return { spots: [], }
  }
  let spans : Map[(Int32, Int32), Temperature] = Map([])
  for (bits, temp) in [(cold, Cold), (warm, Warm), (hot, Hot)] {
    for pc, span in locations {
      if (bits & (1UL << pc)) != 0 {
        spans[span] = temp
      }
    }
  }
  let keys = spans.keys().to_array()
  keys.sort_by_key(x => x.0)
  let spots : Array[Spot] = []
  for key in keys {
    let (start, end) = key
    let temperature = spans[key]
    let i = spots.length() - 1
    if i >= 0 && spots[i].end == start && spots[i].temperature == temperature {
      spots[i] = { ..spots[i], end, }
    } else {
      spots.push({ start, end, temperature, })
    }
  }
  { spots, }
}

///|
pub impl ToJson for Temperature with fn to_json(self) {
  match self {
    Hot => "hot"
    Warm => "warm"
    Cold => "cold"
  }
}

///|
pub impl ToJson for Spot with fn to_json(self) {
  { "start": self.start, "end": self.end, "temperature": self.temperature }
}

///|
pub impl ToJson for Hotspot with fn to_json(self) {
  ToJson::to_json(self.spots)
}
