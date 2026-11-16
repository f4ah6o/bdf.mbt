///|
/// A segment cannot be written from the supplied document or range.
pub suberror SegmentWriteError {
  InvalidSegment(String)
}

///|
fn segment_range_view(
  manifest : @core.Manifest,
  range : @core.Segment,
) -> @core.View raise {
  let view = match segment_view(manifest.views, range.view) {
    Some(value) => value
    None => raise InvalidSegment("segment references an unknown view")
  }
  if range.from < 0 || range.from >= range.to || range.to > view.pages.length() {
    raise InvalidSegment("segment references an invalid page range")
  }
  view
}

///|
/// Collect dependencies iteratively, including resources of nested objects.
fn segment_needs(
  doc : @core.Document,
  ranges : Array[@core.Segment],
) -> Map[String, Bool] raise {
  let pending : Array[String] = []
  for range in ranges {
    let view = segment_range_view(doc.manifest, range)
    for index in range.from..<range.to {
      for layer in view.pages[index].layers {
        pending.push(layer.object)
      }
    }
  }
  let entries : Map[String, @core.Part] = Map([])
  for part in doc.manifest.parts {
    entries[part.hash] = part
  }
  let seen : Map[String, Bool] = Map([])
  while !pending.is_empty() {
    let hash = pending.pop().unwrap()
    if seen.contains(hash) {
      continue
    }
    let part = match entries.get(hash) {
      Some(value) => value
      None => raise InvalidSegment("segment references an unknown part")
    }
    seen[hash] = true
    if part.kind == "obj" {
      let object = @core.decode_object_resources(doc.part(hash))
      for font in object.fonts {
        match font.hash {
          Some(value) => pending.push(value)
          None => ()
        }
      }
      for path in object.paths {
        match path {
          @core.External(value, _) => pending.push(value)
          _ => ()
        }
      }
      for image in object.object.images {
        pending.push(image)
      }
      for child in object.object.objects {
        pending.push(child)
      }
    }
  }
  seen
}

///|
/// Build an unencrypted single-file segment. The selected view keeps all of
/// its page metadata, while only pages in `range` retain layers. Dependencies
/// already referenced by `have` are omitted. The caller must seal the result
/// before sending it to a reader; this function performs no authorization.
pub fn write_unsealed(
  data : Bytes,
  range : @core.Segment,
  have~ : Array[@core.Segment] = [],
) -> Bytes raise {
  let doc = @core.open_single(data)
  for view in doc.manifest.views {
    if (view.kind != "fixed" && view.kind != "flow" && view.kind != "scroll") ||
      view.play is Some(_) {
      raise InvalidSegment("segments require page views without music")
    }
  }
  let need = segment_needs(doc, [range])
  let held = segment_needs(doc, have)
  // This verifies the source's stored parts before copying them.
  let split = @core.single_to_split(data)
  let root = @json.parse(@utf8.decode(split.manifest))
  guard root is Object(fields) else {
    raise InvalidSegment("invalid segment manifest")
  }
  let views = match fields.get("views") {
    Some(Array(value)) => value
    _ => []
  }
  for view in views {
    guard view is Object(view_fields) else {
      raise InvalidSegment("invalid view")
    }
    let id = match view_fields.get("id") {
      Some(String(value)) => value
      _ => ""
    }
    view_fields.remove("textIndex")
    let pages = match view_fields.get("pages") {
      Some(Array(value)) => value
      _ => []
    }
    for index, page in pages {
      guard page is Object(page_fields) else {
        raise InvalidSegment("invalid page")
      }
      if id != range.view || index < range.from || index >= range.to {
        page_fields["layers"] = Json::array([])
      }
    }
  }
  let entries = match fields.get("parts") {
    Some(Array(value)) => value
    _ => []
  }
  let selected : Array[Json] = []
  for entry in entries {
    guard entry is Object(part_fields) else {
      raise InvalidSegment("invalid part")
    }
    let hash = match part_fields.get("h") {
      Some(String(value)) => value
      _ => ""
    }
    if need.contains(hash) && !held.contains(hash) {
      selected.push(entry)
    }
  }
  let result : Map[String, Json] = Map([])
  for key in ["bdf", "opset", "unit", "meta"] {
    match fields.get(key) {
      Some(value) => result[key] = value
      None => ()
    }
  }
  result["views"] = Json::array(views)
  result["parts"] = Json::array(selected)
  result["segment"] = Json::object({
    "view": Json::string(range.view),
    "from": Json::number(range.from.to_double()),
    "to": Json::number(range.to.to_double()),
  })
  let stored : Map[String, Bytes] = Map([])
  for part in split.parts {
    stored[part.hash] = part.data
  }
  @core.split_to_single(@utf8.encode(Json::object(result).stringify()), (
    hash,
    _,
  ) => {
    match stored.get(hash) {
      Some(bytes) => bytes
      None => raise InvalidSegment("missing segment part")
    }
  })
}
