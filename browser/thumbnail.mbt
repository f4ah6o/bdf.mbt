///|
extern "js" fn thumbnail_request_size(request : RenderRequest) -> Int32 =
  #|(request) => request.size

///|
extern "js" fn thumbnail_request_mode(request : RenderRequest) -> String =
  #|(request) => request.mode

///|
extern "js" fn thumbnail_request_dpi(request : RenderRequest) -> Double =
  #|(request) => request.sheetDpi

///|
extern "js" fn thumbnail_request_source(request : RenderRequest) -> String =
  #|(request) => request.source

///|
extern "js" fn thumbnail_canvas_result(
  canvas : RenderCanvas,
  mode : String,
) -> @js_async.Promise[RenderValue] =
  #|async (canvas, mode) => {
  #|  const blob = await canvas.convertToBlob({type: "image/png"});
  #|  return {width: canvas.width, height: canvas.height, mode, blob};
  #|}

///|
async fn render_thumbnail_worker(
  document : RenderDocument,
  view : @core.View,
  request : RenderRequest,
) -> RenderValue {
  let source = match @json.parse(@utf8.decode_lossy(document.raw)) {
    { "meta": { "source": String(source), .. }, .. } if source != "" => source
    _ => thumbnail_request_source(request)
  }
  let region = @thumbnail.plan(
    view,
    source,
    size=thumbnail_request_size(request),
    mode=thumbnail_request_mode(request),
    sheet_dpi=thumbnail_request_dpi(request),
  )
  match view.kind {
    "sheet" =>
      render_sheet_worker(document, view, request, thumbnail=Some(region))
    "scroll" =>
      render_continuous_worker(document, view, request, thumbnail=Some(region))
    _ => render_page_worker(document, view, request, thumbnail=Some(region))
  }
}

///|
#external
pub type BrowserThumbnailOptions

///|
#external
pub type BrowserThumbnailResults

///|
extern "js" fn browser_make_thumbnails(
  data : Bytes,
  worker_url : String,
  options : BrowserThumbnailOptions,
  connect : (BrowserRenderWorker) -> BrowserRenderClient,
) -> @js_async.Promise[BrowserThumbnailResults] =
  #|async (data, workerUrl, options, connect) => {
  #|  const {
  #|    sizes = [96, 160, 256, 480],
  #|    mode = "auto",
  #|    view: requestedView,
  #|    sheetDpi = 72,
  #|    source = "",
  #|  } = options ?? {};
  #|  if (!Array.isArray(sizes) || sizes.length < 1 || sizes.length > 16 ||
  #|      !Array.from(sizes).every(size => Number.isInteger(size) && size >= 1 && size <= 4096)) {
  #|    throw new Error("Expected 1 to 16 integer thumbnail sizes between 1 and 4096");
  #|  }
  #|  if (!["auto", "crop", "fit"].includes(mode)) throw new Error("Invalid thumbnail mode");
  #|  if (!Number.isFinite(sheetDpi) || sheetDpi <= 0) throw new Error("Invalid thumbnail sheet DPI");
  #|  if (typeof source !== "string") throw new Error("Invalid thumbnail source format");
  #|  const worker = new Worker(workerUrl, {type: "module"});
  #|  const client = connect(worker);
  #|  let timeout;
  #|  try {
  #|    const failed = new Promise((_, reject) => {
  #|      timeout = setTimeout(() => reject(new Error("Thumbnail rendering timed out")), 60000);
  #|      worker.addEventListener("error", event => {
  #|        reject(new Error(event.message || "Thumbnail render worker failed"));
  #|      }, {once: true});
  #|    });
  #|    return await Promise.race([failed, (async () => {
  #|      // Opening a buffer transfers it. Keep the caller's bytes available.
  #|      const manifest = await client.open({kind: "buffer", buffer: data.slice().buffer});
  #|      const view = requestedView ?? manifest.views?.[0]?.id;
  #|      if (!view) throw new Error("BDF document has no thumbnail view");
  #|      const results = [];
  #|      for (const size of sizes) {
  #|        const result = await client.thumbnail(view, size, mode, sheetDpi, source);
  #|        results.push({size, ...result});
  #|      }
  #|      return results;
  #|    })()]);
  #|  } finally {
  #|    clearTimeout(timeout);
  #|    client.terminate();
  #|  }
  #|}

///|
/// Render a BDF as PNG thumbnails in a dedicated canvas worker.
#export_name("bdf_make_thumbnails")
pub fn bdf_make_thumbnails(
  data : Bytes,
  worker_url : String,
  options : BrowserThumbnailOptions,
) -> @js_async.Promise[BrowserThumbnailResults] {
  browser_make_thumbnails(data, worker_url, options, render_client)
}
