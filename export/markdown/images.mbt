///|
/// An image drawn by a BDF object, with its bounds in page coordinates.
priv struct ImagePlacement {
  hash : String
  alt : String
  origin : Array[Int32]?
  x0 : Double
  y0 : Double
  x1 : Double
  y1 : Double
}

///|
fn mat_mul(
  a : (Double, Double, Double, Double, Double, Double),
  b : (Double, Double, Double, Double, Double, Double),
) -> (Double, Double, Double, Double, Double, Double) {
  let (a0, a1, a2, a3, a4, a5) = a
  let (b0, b1, b2, b3, b4, b5) = b
  (
    a0 * b0 + a2 * b1,
    a1 * b0 + a3 * b1,
    a0 * b2 + a2 * b3,
    a1 * b2 + a3 * b3,
    a0 * b4 + a2 * b5 + a4,
    a1 * b4 + a3 * b5 + a5,
  )
}

///|
fn matrix_point(
  m : (Double, Double, Double, Double, Double, Double),
  x : Double,
  y : Double,
) -> (Double, Double) {
  let (a, b, c, d, e, f) = m
  (a * x + c * y + e, b * x + d * y + f)
}

///|
fn placement(
  m : (Double, Double, Double, Double, Double, Double),
  hash : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  alt : String,
  origin~ : Array[Int32]? = None,
) -> ImagePlacement {
  let (x0, y0) = matrix_point(m, x, y)
  let (x1, y1) = matrix_point(m, x + w, y)
  let (x2, y2) = matrix_point(m, x, y + h)
  let (x3, y3) = matrix_point(m, x + w, y + h)
  {
    hash,
    alt,
    origin,
    x0: Double::min(Double::min(x0, x1), Double::min(x2, x3)),
    y0: Double::min(Double::min(y0, y1), Double::min(y2, y3)),
    x1: Double::max(Double::max(x0, x1), Double::max(x2, x3)),
    y1: Double::max(Double::max(y0, y1), Double::max(y2, y3)),
  }
}

///|
fn read_markdown_image_object(
  document : @core.Document,
  hash : String,
  proof : SheetImageProof?,
) -> @core.ObjectResources raise {
  if proof is Some(state) {
    match state.children.get(hash) {
      Some(resources) => resources
      None => raise MarkdownError("image object unavailable to sheet proof")
    }
  } else {
    @core.decode_object_resources(document.part(hash))
  }
}

///|
fn collect_images(
  document : @core.Document,
  resources : @core.ObjectResources,
  matrix : (Double, Double, Double, Double, Double, Double),
  depth : Int32,
  out : Array[ImagePlacement],
  inherited~ : Array[(Int32, String, Array[Int32]?)] = [],
  path~ : Array[Int32] = [],
  orderable~ : Bool = true,
  nested_figures~ : Bool = false,
  order_state~ : ImageOrderState = { actual_text: false, },
  on_root_commands~ : ((Array[@render.Command]) -> Unit)? = None,
  sheet_proof~ : SheetImageProof? = None,
  outside_figures~ : Ref[Int]? = None,
) -> Array[String] raise {
  let warnings : Array[String] = []
  if depth > 32 {
    warnings.push("objects draw objects too deep")
    return warnings
  }
  if sheet_proof is Some(proof) && !proof.charge(resources) {
    return warnings
  }
  let commands = @render.compile_object(resources.object) catch {
    _ => {
      warnings.push("image object could not be read")
      return warnings
    }
  }
  if sheet_proof is Some(proof) && commands.any(command =>
      command is (@render.MaskBegin(_, _, _) | @render.MaskEnd | @render.Mark(4, _))) {
    proof.rejected = true
    return warnings
  }
  if on_root_commands is Some(observe) {
    observe(commands)
  }
  let stack : Array[(Double, Double, Double, Double, Double, Double)] = []
  // ActualText has shared pending state across object calls in text extraction.
  // Conservatively retain legacy ordering for this object and descendants.
  let has_actual_text = commands.any(command => command is @render.Mark(4, _))
  if has_actual_text {
    order_state.actual_text = true
  }
  let can_order = orderable && !has_actual_text
  let start = out.length()
  let structure = inherited.copy()
  let mut masking = 0
  let mut current = matrix
  let mut outside_count = 0
  let mut outside_valid = depth == 0 && outside_figures is Some(_)
  for command_index, command in commands {
    if sheet_proof is Some(proof) && proof.rejected {
      return warnings
    }
    if outside_valid {
      match command {
        @render.Use(_) | @render.UseAt(_, _, _) | @render.MaskBegin(_, _, _)
        | @render.MaskEnd | @render.Mark(4, _) | @render.Ext(_) =>
          outside_valid = false
        @render.Mark(kind, _) if kind < 0 || kind > 14 => outside_valid = false
        @render.Image(_, _, _, _, _) | @render.ImageSub(_, _, _, _, _, _, _, _, _) =>
          if structure.is_empty() { outside_count += 1 }
        _ => ()
      }
    }
    // Mask instructions describe alpha coverage. Ignore their images,
    // object references and graphics state just as text extraction does.
    match command {
      @render.MaskBegin(_, _, _) => {
        masking += 1
        continue
      }
      @render.MaskEnd => {
        if masking > 0 {
          masking -= 1
        }
        continue
      }
      _ => ()
    }
    if masking > 0 {
      continue
    }
    match command {
      @render.Mark(kind, payload) => {
        // The text extractor keeps the last DATA value on a figure. The
        // caption needs the unique original mark from the same figure.
        if kind == 14 && sheet_proof is Some(proof) &&
          proof.caption is Some(caption) {
          if caption.seen || payload != caption.id ||
            image_figure_origin(structure) != Some(caption.origin) {
            caption.ambiguous = true
          }
          caption.seen = true
        }
        let origin = path.copy()
        origin.push(command_index)
        image_structure_mark(
          structure,
          kind,
          payload,
          origin=if kind == 10 &&
            can_order &&
            (structure.is_empty() || nested_figures) {
            Some(origin)
          } else {
            None
          },
        )
      }
      @render.Save => stack.push(current)
      @render.Restore =>
        if stack.length() > 0 {
          current = stack.pop().unwrap()
        }
      @render.Transform(a, b, c, d, e, f) =>
        current = mat_mul(current, (a, b, c, d, e, f))
      @render.Translate(x, y) =>
        current = mat_mul(current, (1.0, 0.0, 0.0, 1.0, x, y))
      @render.Scale(x, y) =>
        current = mat_mul(current, (x, 0.0, 0.0, y, 0.0, 0.0))
      @render.Image(hash, x, y, w, h) =>
        out.push(
          placement(
            current,
            hash,
            x,
            y,
            w,
            h,
            image_figure_alt(structure),
            origin=if can_order {
              image_figure_origin(structure)
            } else {
              None
            },
          ),
        )
      @render.ImageSub(hash, x, y, w, h, _, _, _, _) =>
        out.push(
          placement(
            current,
            hash,
            x,
            y,
            w,
            h,
            image_figure_alt(structure),
            origin=if can_order {
              image_figure_origin(structure)
            } else {
              None
            },
          ),
        )
      @render.Use(child) => {
        let child_resources = read_markdown_image_object(document, child, sheet_proof) catch {
          _ => {
            warnings.push("image child object could not be read")
            continue
          }
        }
        for
          warning in collect_images(
            document,
            child_resources,
            current,
            depth + 1,
            out,
            inherited=structure,
            orderable=can_order,
            nested_figures~,
            order_state~,
            sheet_proof~,
            path={
              let child_path = path.copy()
              child_path.push(command_index)
              child_path
            },
          ) {
          warnings.push(warning)
        }
      }
      @render.UseAt(child, x, y) => {
        let child_resources = read_markdown_image_object(document, child, sheet_proof) catch {
          _ => {
            warnings.push("image child object could not be read")
            continue
          }
        }
        let moved = mat_mul(current, (1.0, 0.0, 0.0, 1.0, x, y))
        for
          warning in collect_images(
            document,
            child_resources,
            moved,
            depth + 1,
            out,
            inherited=structure,
            orderable=can_order,
            nested_figures~,
            order_state~,
            sheet_proof~,
            path={
              let child_path = path.copy()
              child_path.push(command_index)
              child_path
            },
          ) {
          warnings.push(warning)
        }
      }
      _ => ()
    }
  }
  // Inherited origins are finalized by the caller. Drop local unclosed
  // figures in one pass, including when many nested figures remain open.
  let unclosed : Map[String, Bool] = Map([])
  for (kind, _, origin) in structure {
    if kind == 10 &&
      origin is Some(open_path) &&
      open_path.length() == path.length() + 1 {
      unclosed[figure_path_key(open_path)] = true
    }
  }
  if !unclosed.is_empty() {
    if sheet_proof is Some(proof) {
      proof.rejected = true
      return warnings
    }
    for i in start..<out.length() {
      if out[i].origin is Some(origin) &&
        unclosed.contains(figure_path_key(origin)) {
        out[i] = { ..out[i], origin: None, }
      }
    }
  }
  // Commit the observation only after the whole root walk succeeds.
  if outside_valid && structure.is_empty() && warnings.is_empty() &&
    outside_figures is Some(count) {
    count.val = outside_count
  }
  // Pending ActualText can escape a child and suppress a later sibling Use.
  // Its presence anywhere therefore disables ordering for this entire layer.
  if depth == 0 && order_state.actual_text {
    for i in start..<out.length() {
      out[i] = { ..out[i], origin: None, }
    }
  }
  warnings
}

///|
fn image_kind(bytes : Bytes) -> (String, String) {
  if bytes.length() >= 8 &&
    bytes[0] == b'\x89' &&
    bytes[1] == b'P' &&
    bytes[2] == b'N' &&
    bytes[3] == b'G' {
    ("png", "image/png")
  } else if bytes.length() >= 2 && bytes[0] == b'\xff' && bytes[1] == b'\xd8' {
    ("jpg", "image/jpeg")
  } else if bytes.length() >= 4 &&
    bytes[0] == b'G' &&
    bytes[1] == b'I' &&
    bytes[2] == b'F' {
    ("gif", "image/gif")
  } else if bytes.length() >= 12 &&
    bytes[0] == b'R' &&
    bytes[1] == b'I' &&
    bytes[2] == b'F' &&
    bytes[3] == b'F' &&
    bytes[8] == b'W' &&
    bytes[9] == b'E' &&
    bytes[10] == b'B' &&
    bytes[11] == b'P' {
    ("webp", "image/webp")
  } else if bytes.length() > 12 && bytes[4:8] == b"ftyp"[:] {
    ("avif", "image/avif")
  } else if bytes.length() >= 2 && bytes[0] == b'B' && bytes[1] == b'M' {
    ("bmp", "image/bmp")
  } else if @utf8.decode_lossy(bytes[:Int32::min(bytes.length(), 1024)]).contains(
      "<svg",
    ) {
    ("svg", "image/svg+xml")
  } else {
    ("bin", "application/octet-stream")
  }
}

///|
fn image_alt(alt : String) -> String {
  if alt == "" {
    "image"
  } else {
    alt.replace(old="]", new="\\]")
  }
}

///|
fn image_markdown(
  document : @core.Document,
  placement : ImagePlacement,
  alt : String,
  mode : String,
  files : Array[MarkdownFile],
  warnings : Array[String],
  emitted : Map[String, String],
) -> String {
  if mode == "none" {
    return ""
  }
  let alt = image_alt(alt)
  match emitted.get(placement.hash) {
    Some(path) => return "![" + alt + "](" + path + ")"
    None => ()
  }
  let bytes = document.part(placement.hash) catch {
    _ => {
      warnings.push("image part could not be read")
      return ""
    }
  }
  let (extension, mime) = image_kind(bytes)
  let path = if mode == "embed" {
    "data:" + mime + ";base64," + @base64.encode(bytes)
  } else {
    let short = "images/" + placement.hash[:16].to_owned() + "." + extension
    let mut name = short
    for file in files {
      if file.name == short && file.bytes != bytes {
        name = "images/" + placement.hash + "." + extension
        break
      }
    }
    files.push({ name, bytes, })
    name
  }
  emitted[placement.hash] = path
  "![" + alt + "](" + path + ")"
}
