///|
struct PsState {
  mut matrix : @render.Matrix
  mut fill : Int32
  mut stroke : Int32
  mut fill_paint : @core.Paint?
  mut stroke_paint : @core.Paint?
  mut alpha : Double
  mut blend : Int32
  mut shadow : Bool
  mut filter : Bool
  mut blocked : Bool
  mut font : @core.Font?
  mut size : Double
  mut align : Int32
  mut baseline : Int32
  mut direction : Int32
  mut spacing : Double
  mut smooth : Bool
}

///|
fn PsState::new() -> PsState {
  {
    matrix: (1, 0, 0, 1, 0, 0),
    fill: 255,
    stroke: 255,
    fill_paint: None,
    stroke_paint: None,
    alpha: 1,
    blend: 0,
    shadow: false,
    filter: false,
    blocked: false,
    font: None,
    size: 10,
    align: 0,
    baseline: 0,
    direction: 0,
    spacing: 0,
    smooth: true,
  }
}

///|
struct PsWriter {
  mut out : StringBuilder
  document : @core.Document
  options : PostScriptOptions
  warnings : Array[String]
  fonts : PsTextCache
  active : Map[String, Bool]
  images : Map[String, PsImage]
  image_errors : Map[String, String]
  objects : Map[String, (@core.ObjectResources, Array[@render.Command])]
  paths : Map[String, Array[@core.Path]]
  mut cached_bytes : Int32
  mut cached_commands : Int32
  mut gs : PsState
  mut output : Int32
  mut instructions : Int32
}

///|
fn PsWriter::emit(self : PsWriter, text : String) -> Unit raise {
  // All emitted operators/data are ASCII; string length equals output bytes.
  if text.length() > self.options.max_output_bytes - self.output {
    raise Limit("PostScript output bytes")
  }
  self.output += text.length()
  self.out.write_string(text)
}

///|
fn PsWriter::unsupported(self : PsWriter, reason : String) -> Unit raise {
  match self.options.unsupported {
    Reject => raise Unsupported(reason)
    OmitWithWarnings =>
      if !ps_has(self.warnings, reason) {
        if self.warnings.length() >= 1024 {
          raise Limit("warnings")
        }
        self.warnings.push(reason)
      }
  }
}

///|
fn PsWriter::drawable(self : PsWriter) -> Bool raise {
  if self.gs.blocked || (self.gs.alpha == 0 && self.gs.blend == 0) {
    return false
  }
  if self.gs.alpha != 1 ||
    self.gs.blend != 0 ||
    self.gs.shadow ||
    self.gs.filter {
    self.unsupported(
      "draw omitted: transparency/blend/shadow/filter requires raster flattening",
    )
    return false
  }
  true
}

///|
fn PsWriter::transform(self : PsWriter, m : @render.Matrix) -> Unit raise {
  self.gs.matrix = ps_mul(self.gs.matrix, m)
  self.emit(ps_matrix(m) + " cm\n")
}

///|
fn PsWriter::path(
  self : PsWriter,
  resources : @core.ObjectResources,
  index : Int32,
) -> String raise {
  if index < 0 || index >= resources.paths.length() {
    raise Invalid("path reference")
  }
  let path = match resources.paths[index] {
    @core.Inline(path) => path
    @core.External(hash, index) => {
      let paths = match self.paths.get(hash) {
        Some(paths) => paths
        None => {
          let data = self.document.part(hash)
          if data.length() > 16777216 ||
            data.length() > 67108864 - self.cached_bytes {
            raise Limit("path cache bytes")
          }
          let reader = @core.Reader::new(data)
          if reader.varuint() > 65536 {
            raise Limit("external path count")
          }
          let paths = @core.decode_path_collection(data)
          self.cached_bytes += data.length()
          self.paths[hash] = paths
          paths
        }
      }
      if index < 0 || index >= paths.length() {
        raise Invalid("external path reference")
      }
      paths[index]
    }
  }
  ps_path(path)
}

///|
fn PsWriter::paint(
  self : PsWriter,
  path : String,
  stroke : Bool,
  even : Bool,
) -> Unit raise {
  if path == "" || !self.drawable() {
    return
  }
  let color = if stroke { self.gs.stroke } else { self.gs.fill }
  let paint = if stroke { self.gs.stroke_paint } else { self.gs.fill_paint }
  if paint is Some(paint) {
    let gradient = ps_gradient(paint, self.options.gray) catch {
      Unsupported(reason) => {
        self.unsupported("paint omitted: " + reason)
        return
      }
      e => raise e
    }
    if gradient == "" {
      return
    }
    self.emit(
      "q n\n" +
      path +
      (if stroke {
        "strokepath W n\n"
      } else if even {
        "W* n\n"
      } else {
        "W n\n"
      }) +
      gradient +
      "Q\n",
    )
  } else {
    if (color & 255) == 0 {
      return
    }
    if (color & 255) != 255 {
      self.unsupported("draw omitted: color alpha requires raster flattening")
      return
    }
    self.emit(
      "n\n" +
      path +
      ps_color(color, self.options.gray) +
      "\n" +
      (if stroke { "S\n" } else if even { "f*\n" } else { "f\n" }),
    )
  }
}

///|
fn PsWriter::image(
  self : PsWriter,
  hash : String,
  source : (Double, Double, Double, Double)?,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit raise {
  for v in [x, y, w, h] {
    ignore(ps_num(v))
  }
  if w == 0 || h == 0 || !self.drawable() {
    return
  }
  if self.image_errors.get(hash) is Some(reason) {
    self.unsupported("image " + hash + " omitted: " + reason)
    return
  }
  let image = match self.images.get(hash) {
    Some(image) => image
    None => {
      let image = ps_image(self.document, hash, self.options.gray) catch {
        Unsupported(reason) => {
          self.image_errors[hash] = reason
          self.unsupported("image " + hash + " omitted: " + reason)
          return
        }
        e => raise e
      }
      if self.images.length() >= 1024 {
        raise Limit("image count")
      }
      if image.data.length() > 67108864 - self.cached_bytes {
        raise Limit("image cache bytes")
      }
      self.cached_bytes += image.data.length()
      self.images[hash] = image
      image
    }
  }
  // Preflight encoding before constructing a potentially large ASCII payload.
  if image.data.length() > (self.options.max_output_bytes - self.output) / 3 {
    raise Limit("image output size")
  }
  let (sx, sy, sw, sh) = source.unwrap_or(
    (0, 0, image.width.to_double(), image.height.to_double()),
  )
  for v in [sx, sy, sw, sh] {
    ignore(ps_num(v))
  }
  self.emit(image.draw(sx, sy, sw, sh, x, y, w, h, self.gs.smooth))
}

///|
fn PsWriter::text(
  self : PsWriter,
  text : String,
  x : Double,
  y : Double,
  advance : Double,
  stroke : Bool,
) -> Unit raise {
  if !self.drawable() {
    return
  }
  let g = self.gs
  let color = if stroke { g.stroke } else { g.fill }
  let paint = if stroke { g.stroke_paint } else { g.fill_paint }
  if paint is None {
    if (color & 255) == 0 {
      return
    }
    if (color & 255) != 255 {
      self.unsupported("text omitted: color alpha requires raster flattening")
      return
    }
  }
  if !stroke && paint is None {
    let commands = self.fonts.fill_text(
      self.document,
      g.font,
      self.options.fallback_font,
      text,
      x,
      y,
      advance,
      g.size,
      g.align,
      g.baseline,
      g.direction,
      g.spacing,
      precise=(g.matrix.0.abs() + g.matrix.2.abs()).max(
          g.matrix.1.abs() + g.matrix.3.abs(),
        ) >
        1,
    ) catch {
      UnsupportedText(reason) => {
        self.unsupported("text omitted: " + reason)
        return
      }
      e => {
        self.unsupported("text omitted: " + e.to_string())
        return
      }
    }
    if commands != "" {
      self.emit(
        "q\n" + ps_color(color, self.options.gray) + "\n" + commands + "Q\n",
      )
    }
    return
  }
  let used_before : Map[String, Bool] = Map([])
  for key, value in self.fonts.used {
    used_before[key] = value
  }
  let path = self.fonts.paths(
    self.document,
    g.font,
    self.options.fallback_font,
    text,
    x,
    y,
    advance,
    g.size,
    g.align,
    g.baseline,
    g.direction,
    g.spacing,
  ) catch {
    UnsupportedText(reason) => {
      self.unsupported("text omitted: " + reason)
      return
    }
    e => {
      self.unsupported("text omitted: " + e.to_string())
      return
    }
  }
  let output_before = self.output
  self.paint(path, stroke, false)
  if self.output == output_before {
    self.fonts.used = used_before
  }
}

///|
fn PsWriter::object(
  self : PsWriter,
  hash : String,
  depth : Int32,
) -> Unit raise {
  if depth >= 64 {
    raise Limit("object depth")
  }
  if self.active.contains(hash) {
    raise Invalid("object cycle")
  }
  self.active[hash] = true
  let (resources, commands) = match self.objects.get(hash) {
    Some(cached) => cached
    None => {
      let data = self.document.part(hash)
      if data.length() > 16777216 ||
        data.length() > 67108864 - self.cached_bytes ||
        self.objects.length() >= 4096 {
        raise Limit("object cache size")
      }
      let resources = @core.decode_object_resources(data)
      if resources.object.ops.length() > 1048576 {
        raise Limit("object instruction bytes")
      }
      let commands = @render.compile_object(resources.object)
      if commands.length() > 1048576 - self.cached_commands {
        raise Limit("compiled instruction cache")
      }
      self.cached_bytes += data.length()
      self.cached_commands += commands.length()
      self.objects[hash] = (resources, commands)
      (resources, commands)
    }
  }
  let saved = { ..self.gs, }
  let stack : Array[PsState] = []
  // type 0=group,1=mask; state and save floor are isolated per object.
  let groups : Array[(Int32, PsState, Int32)] = []
  self.emit("q\n")
  // A soft mask changes the entire preceding group, not just mask commands.
  // Find it before any group content is emitted so opt-in omission is atomic.
  let masked : Map[Int32, Bool] = Map([])
  let openings : Array[Int32] = []
  for i in 0..<commands.length() {
    match commands[i] {
      @render.GroupBegin(_, _, _, _, _, _) => openings.push(i)
      @render.GroupEnd => {
        if openings.length() == 0 {
          raise Invalid("unbalanced group")
        }
        ignore(openings.pop())
      }
      @render.MaskBegin(_, _, _) => {
        if openings.length() == 0 {
          raise Invalid("soft mask outside group")
        }
        masked[openings[openings.length() - 1]] = true
      }
      _ => ()
    }
  }
  if openings.length() != 0 {
    raise Invalid("unclosed group")
  }
  for ci in 0..<commands.length() {
    let command = commands[ci]
    self.instructions += 1
    if self.instructions > self.options.max_instructions {
      raise Limit("expanded instruction budget")
    }
    match command {
      @render.Save => {
        if stack.length() >= 256 {
          raise Limit("save depth")
        }
        stack.push({ ..self.gs, })
        self.emit("q\n")
      }
      @render.Restore => {
        let floor = if groups.length() == 0 {
          0
        } else {
          let (_, _, n) = groups[groups.length() - 1]
          n
        }
        if stack.length() <= floor {
          raise Invalid("unbalanced Restore")
        }
        self.gs = stack.pop().unwrap()
        self.emit("Q\n")
      }
      @render.Transform(a, b, c, d, e, f) => self.transform((a, b, c, d, e, f))
      @render.Translate(x, y) => self.transform((1, 0, 0, 1, x, y))
      @render.Scale(x, y) => self.transform((x, 0, 0, y, 0, 0))
      @render.ClipPath(index, rule) => {
        let path = self.path(resources, index)
        self.emit("n\n" + path + (if rule == 1 { "W* n\n" } else { "W n\n" }))
      }
      @render.ClipRect(x, y, w, h) =>
        self.emit("n " + ps_numbers([x, y, w, h]) + " re W n\n")
      @render.FillColor(c) => {
        self.gs.fill = c
        self.gs.fill_paint = None
      }
      @render.StrokeColor(c) => {
        self.gs.stroke = c
        self.gs.stroke_paint = None
      }
      @render.FillPaint(i) => {
        if i < 0 || i >= resources.paints.length() {
          raise Invalid("paint reference")
        }
        self.gs.fill_paint = Some(resources.paints[i])
      }
      @render.StrokePaint(i) => {
        if i < 0 || i >= resources.paints.length() {
          raise Invalid("paint reference")
        }
        self.gs.stroke_paint = Some(resources.paints[i])
      }
      @render.Line(width, cap, join, miter) => {
        if width <= 0 || cap < 0 || cap > 2 || join < 0 || join > 2 || miter < 1 {
          raise Invalid("line style")
        }
        self.emit(
          ps_num(width) +
          " w " +
          cap.to_string() +
          " J " +
          join.to_string() +
          " j " +
          ps_num(miter) +
          " M\n",
        )
      }
      @render.Dash(values, offset) => {
        if values.length() > 1024 {
          raise Limit("dash count")
        }
        let mut positive = false
        for n in values {
          if n < 0 {
            raise Invalid("negative dash")
          }
          if n > 0 {
            positive = true
          }
        }
        if values.length() > 0 && !positive {
          raise Invalid("all-zero dash")
        }
        self.emit("[" + ps_numbers(values) + "] " + ps_num(offset) + " d\n")
      }
      @render.Alpha(a) => {
        ignore(ps_num(a))
        if a < 0 || a > 1 {
          raise Invalid("alpha")
        }
        self.gs.alpha = a
      }
      @render.Blend(b) => self.gs.blend = b
      @render.Shadow(color, blur, x, y) => {
        ignore(ps_numbers([blur, x, y]))
        if blur < 0 {
          raise Invalid("shadow blur")
        }
        self.gs.shadow = (color & 255) != 0 && (blur != 0 || x != 0 || y != 0)
      }
      @render.Filter(value) => self.gs.filter = value != "" && value != "none"
      @render.Font(index, size) => {
        if index < 0 || index >= resources.fonts.length() {
          raise Invalid("font reference")
        }
        ignore(ps_num(size))
        self.gs.font = Some(resources.fonts[index])
        self.gs.size = size
      }
      @render.TextStyle(a, b, d, s) => {
        ignore(ps_num(s))
        self.gs.align = a
        self.gs.baseline = b
        self.gs.direction = d
        self.gs.spacing = s
      }
      @render.FillRect(x, y, w, h) =>
        self.paint(ps_numbers([x, y, w, h]) + " re\n", false, false)
      @render.StrokeRect(x, y, w, h) =>
        self.paint(ps_numbers([x, y, w, h]) + " re\n", true, false)
      @render.FillPath(i, r) =>
        self.paint(self.path(resources, i), false, r == 1)
      @render.StrokePath(i) => self.paint(self.path(resources, i), true, false)
      @render.FillPathAt(i, r, x, y) => {
        let saved = { ..self.gs, }
        self.emit("q\n")
        self.transform((1, 0, 0, 1, x, y))
        self.paint(self.path(resources, i), false, r == 1)
        self.gs = saved
        self.emit("Q\n")
      }
      @render.FillPathRun(rule, paths) =>
        for path in paths {
          self.instructions += 1
          if self.instructions > self.options.max_instructions {
            raise Limit("expanded path placements")
          }
          let saved = { ..self.gs, }
          self.emit("q\n")
          self.transform((1, 0, 0, 1, path.x, path.y))
          self.paint(self.path(resources, path.path), false, rule == 1)
          self.gs = saved
          self.emit("Q\n")
        }
      @render.ClearRect(_, _, _, _) =>
        self.unsupported(
          "clearRect omitted: compositing requires raster flattening",
        )
      @render.FillText(t, x, y, a) => self.text(t, x, y, a, false)
      @render.StrokeText(t, x, y, a) => self.text(t, x, y, a, true)
      @render.Image(hash, x, y, w, h) => self.image(hash, None, x, y, w, h)
      @render.ImageSub(hash, sx, sy, sw, sh, x, y, w, h) =>
        self.image(hash, Some((sx, sy, sw, sh)), x, y, w, h)
      @render.Smoothing(value, _) => self.gs.smooth = value
      @render.Use(hash) => self.object(hash, depth + 1)
      @render.UseAt(hash, x, y) => {
        let saved = { ..self.gs, }
        self.emit("q\n")
        self.transform((1, 0, 0, 1, x, y))
        self.object(hash, depth + 1)
        self.gs = saved
        self.emit("Q\n")
      }
      @render.GroupBegin(alpha, blend, x, y, w, h) => {
        ignore(ps_numbers([alpha, x, y, w, h]))
        if groups.length() >= 64 {
          raise Limit("group depth")
        }
        let parent = self.gs
        groups.push((0, { ..parent, }, stack.length()))
        self.emit("q [] 0 d 0 J 0 j 10 M\n")
        self.emit(ps_group_clip(parent.matrix, x, y, w, h))
        self.gs = {
          ..PsState::new(),
          matrix: parent.matrix,
          fill: parent.fill,
          stroke: parent.stroke,
          fill_paint: parent.fill_paint,
          stroke_paint: parent.stroke_paint,
          font: parent.font,
          size: parent.size,
          blocked: parent.blocked,
        }
        if alpha != 1 ||
          blend != 0 ||
          parent.shadow ||
          parent.filter ||
          masked.contains(ci) {
          self.unsupported(
            "group omitted: alpha/blend/shadow/filter/soft mask requires raster flattening",
          )
          self.gs.blocked = true
        }
      }
      @render.MaskBegin(_, _, _) => {
        if groups.length() >= 64 {
          raise Limit("mask depth")
        }
        self.unsupported(
          "masked content omitted: soft mask requires raster flattening",
        )
        groups.push((1, { ..self.gs, }, stack.length()))
        self.emit("q\n")
        self.gs.blocked = true
      }
      @render.GroupEnd | @render.MaskEnd => {
        let want = match command {
          @render.GroupEnd => 0
          _ => 1
        }
        guard groups.pop() is Some((kind, state, floor)) else {
          raise Invalid("unbalanced group/mask")
        }
        if kind != want {
          raise Invalid("mismatched group/mask")
        }
        while stack.length() > floor {
          ignore(stack.pop())
          self.emit("Q\n")
        }
        self.gs = state
        self.emit("Q\n")
      }
      @render.Link(_, _, _, _, _) | @render.Mark(_, _) | @render.Ext(_) => ()
    }
  }
  if groups.length() != 0 {
    raise Invalid("unclosed group/mask")
  }
  while stack.length() > 0 {
    ignore(stack.pop())
    self.emit("Q\n")
  }
  self.gs = saved
  self.emit("Q\n")
  self.active.remove(hash)
}

///|
// The temporary group surface is an axis-aligned rectangle in transformed
// page space, not the rotated local rectangle. Restore the CTM without
// grestore, which would discard the newly established clipping path.
fn ps_group_clip(
  m : @render.Matrix,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> String raise {
  let xs : Array[Double] = []
  let ys : Array[Double] = []
  for (px, py) in [(x, y), (x + w, y), (x, y + h), (x + w, y + h)] {
    xs.push(m.0 * px + m.2 * py + m.4)
    ys.push(m.1 * px + m.3 * py + m.5)
  }
  let mut x0 = xs[0]
  let mut x1 = xs[0]
  let mut y0 = ys[0]
  let mut y1 = ys[0]
  for v in xs {
    x0 = x0.min(v)
    x1 = x1.max(v)
  }
  for v in ys {
    y0 = y0.min(v)
    y1 = y1.max(v)
  }
  "matrix currentmatrix [" +
  ps_numbers([m.0, m.1, m.2, m.3, m.4, m.5]) +
  "] matrix invertmatrix concat n " +
  ps_numbers([x0, y0, x1 - x0, y1 - y0]) +
  " re W n setmatrix\n"
}
