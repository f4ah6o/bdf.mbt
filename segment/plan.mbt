///|
/// Default number of pages in a requested segment, as in upstream segment.
pub const DEFAULT_PAGES : Int32 = 10

///|
/// A request names a view or page range that the manifest does not contain.
pub suberror SegmentRequestError {
  InvalidRequest(String)
}

///|
fn segment_view(views : Array[@core.View], id : String) -> @core.View? {
  for view in views {
    if view.id == id {
      return Some(view)
    }
  }
  None
}

///|
/// Validate a request and return the aligned, zero-based half-open page range.
/// An empty view chooses the first view and a nonpositive size uses 10 pages.
/// Every range in `have` must reference a nonempty range in an existing view.
/// This function only plans a range: it does not produce, authorize, encrypt,
/// or send a segment.
pub fn plan(
  manifest : @core.Manifest,
  page : Int32,
  view~ : String = "",
  have~ : Array[@core.Segment] = [],
  pages~ : Int32 = DEFAULT_PAGES,
) -> @core.Segment raise SegmentRequestError {
  if manifest.views.is_empty() {
    raise InvalidRequest("the document has no views")
  }
  let selected = if view == "" {
    manifest.views[0]
  } else {
    match segment_view(manifest.views, view) {
      Some(value) => value
      None => raise InvalidRequest("no view " + view)
    }
  }
  let count = selected.pages.length()
  if page < 0 || page >= count {
    raise InvalidRequest("no requested page in view " + selected.id)
  }
  for range in have {
    let held = match segment_view(manifest.views, range.view) {
      Some(value) => value
      None => raise InvalidRequest("have references an unknown view")
    }
    if range.from < 0 ||
      range.from >= range.to ||
      range.to > held.pages.length() {
      raise InvalidRequest("have references an invalid page range")
    }
  }
  let size = if pages <= 0 { DEFAULT_PAGES } else { pages }
  let from = page / size * size
  // Avoid overflowing Int when a large requested size exceeds the remainder.
  let to = if size >= count - from { count } else { from + size }
  { view: selected.id, from, to, }
}
