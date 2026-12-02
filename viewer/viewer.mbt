///|
#derive(Debug, Eq)
pub(all) enum Layout {
  Single
  Spread
  Continuous
}

///|
pub(all) struct Placement {
  index : Int32
  x : Double
  y : Double
  width : Double
  height : Double
}

///|
pub(all) struct Viewer {
  mut layout : Layout
  mut zoom : Double
  mut page : Int32
  mut view_id : String
}

///|
pub suberror ViewerError {
  InvalidZoom
  NoSuchPage
  NoSuchView
}

///|
pub fn Viewer::new() -> Viewer {
  { layout: Single, zoom: 1.0, page: 0, view_id: "", }
}

///|
pub fn Viewer::set_layout(self : Viewer, value : Layout) -> Unit {
  self.layout = value
}

///|
pub fn Viewer::set_zoom(self : Viewer, value : Double) -> Unit raise {
  if value.is_nan() || value <= 0.0 || value > 8.0 {
    raise InvalidZoom
  }
  self.zoom = value
}

///|
pub fn Viewer::set_view(
  self : Viewer,
  document : @core.Manifest,
  id : String,
) -> Unit raise {
  for v in document.views {
    if v.id == id {
      self.view_id = id
      self.page = 0
      return
    }
  }
  raise NoSuchView
}

///|
pub fn Viewer::scroll_to_page(
  self : Viewer,
  view : @core.View,
  index : Int32,
) -> Placement raise {
  let pages = self.placements(view)
  if index < 0 || index >= pages.length() {
    raise NoSuchPage
  }
  self.page = index
  pages[index]
}

///|
/// Produce device-independent page positions. A browser host owns scrolling,
/// lazy rasterization, observers, and actual Canvas allocation.
pub fn Viewer::placements(self : Viewer, view : @core.View) -> Array[Placement] {
  self.placements_in(view, 0.0)
}

///|
/// Place each row in a viewport, centering it when it is narrower than the
/// viewport. Rows wider than the viewport start at the scrolling origin.
pub fn Viewer::placements_in(
  self : Viewer,
  view : @core.View,
  viewport_width : Double,
) -> Array[Placement] {
  let result : Array[Placement] = []
  let mut y = 0.0
  let gap = if view.kind == "scroll" || self.layout == Continuous {
    0.0
  } else {
    16.0
  }
  let zoom = self.zoom
  let pages = view.pages
  match (if view.kind == "scroll" { Single } else { self.layout }) {
    Single | Continuous =>
      for index, page in pages {
        let width = page.width * zoom
        let height = page.height * zoom
        let x = if viewport_width > width {
          (viewport_width - width) / 2.0
        } else {
          0.0
        }
        result.push({ index, x, y, width, height, })
        y += height + gap
      }
    Spread => {
      let mut index = 0
      while index < pages.length() {
        let page = pages[index]
        let width = page.width * zoom
        let height = page.height * zoom
        let has_next = index + 1 < pages.length()
        let row_width = if has_next {
          width + gap + pages[index + 1].width * zoom
        } else {
          width
        }
        let left = if viewport_width > row_width {
          (viewport_width - row_width) / 2.0
        } else {
          0.0
        }
        let first_x = if view.direction == "rtl" && has_next {
          left + pages[index + 1].width * zoom + gap
        } else {
          left
        }
        result.push({ index, x: first_x, y, width, height, })
        let mut row_height = height
        if index + 1 < pages.length() {
          let next = pages[index + 1]
          let next_height = next.height * zoom
          result.push({
            index: index + 1,
            x: if view.direction == "rtl" {
              left
            } else {
              left + width + gap
            },
            y,
            width: next.width * zoom,
            height: next_height,
          })
          if next_height > row_height {
            row_height = next_height
          }
        }
        y += row_height + gap
        index += 2
      }
    }
  }
  result
}
