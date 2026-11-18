///|
// Mirror the structural container transitions of render/text_structure.mbt.
// Paragraph/heading marks reserve leaves; they do not open containers.
// Each object receives a copy, so child marks cannot leak back to its caller.
fn image_structure_mark(
  stack : Array[(Int32, String, Array[Int32]?)],
  kind : Int32,
  payload : String,
  origin~ : Array[Int32]? = None,
) -> Unit {
  let top = fn() {
    match stack.last() {
      Some((kind, _, _)) => kind
      None => -1
    }
  }
  match kind {
    7 | 9 | 10 => stack.push((kind, payload, origin))
    8 | 2 => {
      if top() == kind {
        ignore(stack.pop())
      }
      let parent = if kind == 8 { 7 } else { 9 }
      if top() == parent {
        stack.push((kind, payload, origin))
      }
    }
    11 => {
      if top() == 8 || top() == 2 {
        ignore(stack.pop())
      }
      ignore(stack.pop())
    }
    _ => ()
  }
}

///|
fn image_figure_alt(stack : Array[(Int32, String, Array[Int32]?)]) -> String {
  for i = stack.length() - 1; i >= 0; i = i - 1 {
    let (kind, alt, _) = stack[i]
    if kind == 10 {
      return alt
    }
  }
  ""
}

///|
fn image_figure_origin(
  stack : Array[(Int32, String, Array[Int32]?)],
) -> Array[Int32]? {
  for i = stack.length() - 1; i >= 0; i = i - 1 {
    let (kind, _, origin) = stack[i]
    if kind == 10 {
      return origin
    }
  }
  None
}
