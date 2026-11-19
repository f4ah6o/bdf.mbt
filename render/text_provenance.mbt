///|
/// A processed figure mark's origin within one object extraction.
/// `path` contains Use/UseAt command indices followed by the Mark10 index.
/// It is local to this extraction, not a resource hash or persistent document ID.
pub(all) struct FigureOrigin {
  node : Int32
  path : Array[Int32]
}

///|
/// Extract legacy text content plus optional figure-command provenance.
/// Masked marks and children skipped by ActualText produce no origin entries.
/// Existing text fields, traversal, and extraction limits are unchanged.
pub fn extract_text_with_figure_origins(
  object : @core.ObjectResources,
  resolve : (String) -> @core.ObjectResources? raise,
  matrix~ : Matrix = (1.0, 0.0, 0.0, 1.0, 0.0, 0.0),
) -> (TextContent, Array[FigureOrigin]) raise {
  let origins : Array[FigureOrigin] = []
  let (content, _) = extract_text_internal(
    object,
    resolve,
    TextExtractionBudget::new(),
    false,
    matrix~,
    figure_origins=Some(origins),
  )
  (content, origins)
}

///|
/// Extract text and figure provenance, plus the semantic container indices
/// that own an image. Root images have no index. This includes zero-area
/// images and excludes soft masks.
pub fn extract_text_with_media_origins(
  object : @core.ObjectResources,
  resolve : (String) -> @core.ObjectResources? raise,
) -> (TextContent, Array[FigureOrigin], Map[Int32, Bool]) raise {
  let origins : Array[FigureOrigin] = []
  let image_containers : Map[Int32, Bool] = Map([])
  let (content, _) = extract_text_internal(
    object,
    resolve,
    TextExtractionBudget::new(),
    false,
    figure_origins=Some(origins),
    image_containers=Some(image_containers),
  )
  (content, origins, image_containers)
}

///|
/// Extract text and the semantic containers that own images, using a budget
/// shared by the caller across related objects. No figure paths are collected.
pub fn extract_text_with_image_containers(
  object : @core.ObjectResources,
  resolve : (String) -> @core.ObjectResources? raise,
  budget : TextExtractionBudget,
) -> (TextContent, Map[Int32, Bool]) raise {
  let image_containers : Map[Int32, Bool] = Map([])
  let (content, _) = extract_text_internal(
    object,
    resolve,
    budget,
    false,
    image_containers=Some(image_containers),
  )
  (content, image_containers)
}
