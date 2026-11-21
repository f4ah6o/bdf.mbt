///|
pub suberror ThumbnailError {
  InvalidThumbnail(String)
}

///|
pub(all) struct Region {
  mode : String
  width : Double
  height : Double
  pixel_width : Int32
  pixel_height : Int32
}

///|
/// Plan the top-left region of a view and the dimensions of its thumbnail.
/// Page and region dimensions are in BDF points.
pub fn plan(
  view : @core.View,
  source : String,
  size~ : Int32 = 256,
  mode~ : String = "auto",
  sheet_dpi~ : Double = 72.0,
) -> Region raise {
  if size < 1 || size > 4096 {
    raise InvalidThumbnail("thumbnail size must be between 1 and 4096")
  }
  let sheet = view.kind == "sheet"
  let scroll = view.kind == "scroll"
  let (width, height) = if sheet {
    @render.sheet_size(view)
  } else if scroll {
    let layout = @render.continuous_layout(view)
    (layout.width, layout.height)
  } else {
    guard view.pages.get(0) is Some(page) else {
      raise InvalidThumbnail("thumbnail view has no pages")
    }
    (page.width, page.height)
  }
  let mode = match mode {
    "crop" | "fit" => mode
    "auto" =>
      if sheet || scroll {
        "crop"
      } else {
        match source.to_lower() {
          "docx"
          | "html"
          | "htm"
          | "xhtml"
          | "md"
          | "markdown"
          | "xlsx"
          | "xlsm"
          | "csv"
          | "tsv"
          | "tab"
          | "parquet"
          | "font"
          | "ttf"
          | "otf"
          | "woff"
          | "woff2"
          | "mp3"
          | "m4a"
          | "aac"
          | "flac"
          | "ogg"
          | "opus"
          | "wav"
          | "aiff"
          | "mml"
          | "midi"
          | "musicxml" => "crop"
          "" | "pdf" | "tiff" | "tif" =>
            if height > width {
              "crop"
            } else {
              "fit"
            }
          _ => "fit"
        }
      }
    _ => raise InvalidThumbnail("thumbnail mode must be auto, crop or fit")
  }
  if sheet {
    if sheet_dpi.is_nan() || sheet_dpi.is_inf() || sheet_dpi <= 0.0 {
      raise InvalidThumbnail("thumbnail sheet DPI must be finite and positive")
    }
    let side = (size.to_double() * 72.0 / sheet_dpi).max(96.0).min(480.0)
    let side = if width > 0.0 && height > 0.0 {
      side.min(width).min(height)
    } else {
      side
    }
    return {
      mode,
      width: side,
      height: side,
      pixel_width: size,
      pixel_height: size,
    }
  }
  if width <= 0.0 ||
    height <= 0.0 ||
    width.is_nan() ||
    height.is_nan() ||
    width.is_inf() ||
    height.is_inf() {
    raise InvalidThumbnail(
      "thumbnail view dimensions must be finite and positive",
    )
  }
  if mode == "crop" {
    let side = if scroll { width } else { width.min(height) }
    return {
      mode,
      width: side,
      height: side,
      pixel_width: size,
      pixel_height: size,
    }
  }
  let height = if scroll { height.min(3.0 * width) } else { height }
  let longest = width.max(height)
  let pixels = size.to_double()
  {
    mode,
    width,
    height,
    pixel_width: (width / longest * pixels + 0.5).to_int().max(1),
    pixel_height: (height / longest * pixels + 0.5).to_int().max(1),
  }
}

///|
/// Render and encode a thumbnail via a host rasterizer. The rasterizer receives
/// the planned top-left region and returns row-major straight-alpha RGBA.
pub fn make_png(
  region : Region,
  rasterize : (Region) -> Bytes raise,
) -> Bytes raise {
  if region.pixel_width < 1 ||
    region.pixel_width > 4096 ||
    region.pixel_height < 1 ||
    region.pixel_height > 4096 {
    raise InvalidThumbnail("thumbnail dimensions must be between 1 and 4096")
  }
  @raster.encode_png(region.pixel_width, region.pixel_height, rasterize(region))
}
