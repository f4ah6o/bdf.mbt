// Adapted from bdf-go a5e4d7a6 DrawingML chart.go (MIT).
// Copyright and permission notice: ../../compat/shared_chart/UPSTREAM-LICENSE.
///|
priv struct CrLegend {
  text : String
  fill : UInt32?
  gradient : ChartGradient?
  line : CrLine?
  marker : Bool
}

///|
fn ChartRenderer::legend(
  self : ChartRenderer,
  lg : ChartNode,
  initial_top : Double,
  initial_bottom : Double,
  initial_left : Double,
  initial_right : Double,
  paint~ : Bool,
) -> (Double, Double, Double, Double) raise {
  let entries : Array[CrLegend] = []
  for p in self.model.plots {
    if (p.kind == "pie" || p.kind == "doughnut") && p.series.length() > 0 {
      let se = p.series[0]
      let varied : ChartPlot = { ..p, vary: true, series: [se], }
      for i, _ in se.vals {
        entries.push({
          text: if i < se.cats.length() {
            se.cats[i]
          } else {
            (i + 1).to_string()
          },
          fill: self.series_fill(varied, se, i),
          gradient: None,
          line: None,
          marker: false,
        })
      }
    } else {
      let line_key = p.kind == "line" || p.kind == "scatter"
      for se in p.series {
        entries.push({
          text: se.name,
          fill: if line_key {
            self.marker_fill(p, se)
          } else {
            self.series_fill(p, se, -1)
          },
          gradient: if p.kind == "bar" {
            chart_child(se.sp_pr, "gradFill").bind(chart_gradient)
          } else if p.kind == "area" {
            chart_child(se.sp_pr, "gradFill").bind(chart_srgb_gradient)
          } else {
            None
          },
          line: if line_key {
            self.series_line(p, se, -1)
          } else {
            None
          },
          marker: line_key &&
          p.markers &&
          chart_attr(chart_child(se.marker, "symbol"), "val", "auto") != "none",
        })
      }
    }
  }
  let deleted : Map[Int32, Bool] = Map([])
  for n in lg.children_named("legendEntry") {
    if cr_flag(Some(n), "delete") {
      deleted[cr_value(Some(n), "idx", -1).to_int()] = true
    }
  }
  let kept : Array[CrLegend] = []
  for i, e in entries {
    if !deleted.contains(i) {
      kept.push(e)
    }
  }
  if kept.length() == 0 {
    return (initial_top, initial_bottom, initial_left, initial_right)
  }
  let st = self.style(lg.child("txPr"), self.base_size(), false)
  let lh = self.line_height(st) * 1.2
  let key = st.size * 0.7
  let mut key_width = key + 4
  for e in kept {
    if e.line is Some(_) || e.marker {
      key_width = key * 2 + 4
    }
  }
  fn draw(e : CrLegend, x : Double, y : Double) -> Unit raise {
    if !paint {
      return
    }
    let cy = y + lh / 2
    if e.line is Some(_) || e.marker {
      self.stroke(e.line, x, cy, x + key * 2, cy)
      if e.marker {
        self.marker(None, e.fill, x + key, cy, "square", key * 0.7)
      }
      self.label(st, e.text, x + key * 2 + 4, cy, "l", "m")
    } else {
      if !self.validate_only {
        self.obj.save()
      }
      if e.gradient is Some(gradient) {
        self.set_gradient_fill(gradient, key, key)
      } else if e.fill is Some(c) && !self.validate_only {
        self.obj.fill_color(c)
      }
      if e.gradient is Some(_) || e.fill is Some(_) {
        let key_top = cy - key / 2
        if self.validate_only {
          cr_geometry([x, key_top, key])
        } else {
          self.obj.fill_rect(
            Float::from_double(x),
            Float::from_double(key_top),
            Float::from_double(key),
            Float::from_double(key),
          )
        }
      }
      if !self.validate_only {
        self.obj.restore()
      }
      self.label(st, e.text, x + key + 4, cy, "l", "m")
    }
  }
  let pos = chart_attr(lg.child("legendPos"), "val", "r")
  let overlay = cr_flag(Some(lg), "overlay")
  let mut top = initial_top
  let mut bottom = initial_bottom
  let mut left = initial_left
  let mut right = initial_right
  if pos == "b" || pos == "t" {
    let widths = kept.map(e => key_width + (self.opt.measure)(st, e.text) + 12)
    let mut total = 0.0
    for width in widths {
      total += width
    }
    let mut x = (self.w - total) / 2
    let y = if pos == "t" { top } else { bottom - lh }
    for i, e in kept {
      draw(e, x, y)
      x += widths[i]
    }
    if !overlay {
      if pos == "t" {
        top += lh + 4
      } else {
        bottom -= lh + 4
      }
    }
  } else {
    let mut max_width = 0.0
    for e in kept {
      max_width = max_width.max(key_width + (self.opt.measure)(st, e.text))
    }
    let total = lh * kept.length().to_double()
    let mut y = if pos == "tr" { top } else { top + (bottom - top - total) / 2 }
    let x = if pos == "l" { left } else { right - max_width }
    for e in kept {
      draw(e, x, y)
      y += lh
    }
    if !overlay {
      if pos == "l" {
        left += max_width + 8
      } else {
        right -= max_width + 8
      }
    }
  }
  (top, bottom, left, right)
}
