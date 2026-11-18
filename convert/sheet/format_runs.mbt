///|
/// Opt-in single-line numeric display pieces. Gaps reserve the measured
/// advance of their text without emitting searchable glyphs. Only the first
/// fill is expanded (up to 65,536 generated characters). Only unwrapped,
/// unrotated general/left/right/center alignment without rich runs is supported.
/// Text pieces must match the normalized cell display value. The cell's
/// complete value remains independent metadata; absent/None keeps legacy bytes.
pub(all) enum GridFormatPiece {
  Text(String)
  Gap(String)
  Fill(Char)
}

///|
priv struct GridFormatRun {
  text : String
  width : Double
}

///|
fn grid_format_runs(
  pieces : Array[GridFormatPiece],
  available : Double,
  bold : Bool,
  advance : (Char, Bool) -> Double,
) -> Array[GridFormatRun] {
  let runs : Array[GridFormatRun] = []
  let mut width = 0.0
  let mut fill : (Int32, Char)? = None
  let mut shown = 0
  for piece in pieces {
    if shown >= 1024 {
      break
    }
    match piece {
      Fill(ch) => if fill is None { fill = Some((runs.length(), ch)) }
      Text(text) | Gap(text) => {
        let mut w = 0.0
        let visible = StringBuilder()
        for ch in text {
          match piece {
            Gap(_) => w += advance(ch, bold)
            _ => {
              if ch == '\n' {
                shown += 1
              } else {
                let ch = if ch == '\t' { ' ' } else { ch }
                if ch.to_int() >= 0x20 {
                  visible.write_char(ch)
                  w += advance(ch, bold)
                  shown += 1
                }
              }
              if shown >= 1024 {
                break
              }
            }
          }
        }
        runs.push({ text: visible.to_string(), width: w, })
        width += w
      }
    }
  }
  if fill is Some((index, ch)) {
    let step = advance(ch, bold)
    let count = Int32::max(
      0,
      ((available - width) / Double::max(step, 0.01)).to_int(),
    )
    // Bound generated padding independently of the 1,024 source-character limit.
    let count = Int32::min(count, 65536)
    if count > 0 {
      let run = {
        text: if grid_format_space(ch) {
          ""
        } else {
          ch.to_string().repeat(count)
        },
        width: step * count.to_double(),
      }
      runs.insert(index, run)
    }
  }
  runs
}

///|
// Unicode White_Space, not the smaller set of legal line-break spaces.
fn grid_format_space(ch : Char) -> Bool {
  let c = ch.to_int()
  (c >= 0x09 && c <= 0x0d) || c == 0x20 || c == 0x85 || c == 0xa0 ||
  c == 0x1680 || (c >= 0x2000 && c <= 0x200a) || c == 0x2028 ||
  c == 0x2029 || c == 0x202f || c == 0x205f || c == 0x3000
}
