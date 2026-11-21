///|
#external
priv type ViewerConverter

///|
#external
priv type ViewerFileData

///|
#external
priv type ViewerFileOptions

///|
#external
priv type ViewerConversion

///|
extern "js" fn viewer_converter_streams(converter : ViewerConverter) -> Bool =
  #|(converter) => !!(converter.open&&converter.page&&converter.finish&&converter.close)

///|
extern "js" fn viewer_convert(
  converter : ViewerConverter,
  data : ViewerFileData,
  options : ViewerFileOptions,
  streaming : Bool,
  renderer : BrowserRenderClient,
  active : () -> Bool,
) -> @js_async.Promise[ViewerConversion] =
  #|async (converter,data,options,streaming,renderer,active) => {
  #| const {onPreviewComplete,onPreviewFailure,onBatchResult,signal,...wire}=options??{};
  #| delete wire.acceptedPreviewKinds;
  #| if(streaming && wire.progressivePreview===true && !wire.docxPreview?.only && converter.progressiveXlsx===true && typeof renderer.addView==='function')wire.acceptedPreviewKinds=['sheetViews'];
  #| if(wire.docxPreview?.view==='both' && streaming && wire.progressivePreview===true && converter.detectDocx && typeof renderer.addPage==='function' && typeof renderer.replace==='function' && await renderer.supportsDocxBoth?.()){
  #|   wire.acceptedPreviewKinds=[...(wire.acceptedPreviewKinds??[]),'docxBoth'];
  #| }
  #| if(wire.docxPreview?.view==='pages' && !wire.params?.views && !wire.views && !wire.format){
  #|   if(converter.progressiveDocx===true){
  #|     if(streaming && wire.progressivePreview===true && typeof renderer.addPage==='function')
  #|       wire.acceptedPreviewKinds=[...(wire.acceptedPreviewKinds??[]),'docxPages'];
  #|   }else{
  #|     if(wire.docxPreview.only===true){
  #|       delete wire.progressivePreview;
  #|       delete wire.acceptedPreviewKinds;
  #|     }
  #|     delete wire.docxPreview;
  #|     let first=await (streaming?converter.open(data,wire):converter.convert(data,wire));
  #|     if(first.format!=='docx')return first;
  #|     if(first.stream!=null)await converter.close(first.stream);
  #|     first=null;
  #|     if(!active()||signal?.aborted)throw new DOMException('Preview superseded','AbortError');
  #|     return converter.convert(data,{...wire,params:{...wire.params,views:'pages'}});
  #|   }
  #| }
  #| return streaming?converter.open(data,wire):converter.convert(data,wire);
  #|}

///|
extern "js" fn viewer_conversion_source(
  result : ViewerConversion,
) -> RenderSourceInput =
  #|(result) => ({kind:'buffer',buffer:result.bdf.buffer.slice(result.bdf.byteOffset,result.bdf.byteOffset+result.bdf.byteLength)})

///|
extern "js" fn viewer_conversion_pages(result : ViewerConversion) -> Int32 =
  #|(result) => result.pages??0

///|
extern "js" fn viewer_conversion_has_stream(result : ViewerConversion) -> Bool =
  #|(result) => result.stream!==undefined

///|
extern "js" fn viewer_conversion_provisional(result : ViewerConversion, converter : ViewerConverter) -> Bool =
  #|(result,converter) => result.provisional===true || (result.format==='pdf' && converter.progressivePdf && !converter.progressivePptx && result.stream!==undefined)

///|
extern "js" fn viewer_sheet_preview_kind(result : ViewerConversion) -> String =
  #|result => result.previewKind??''

///|
extern "js" fn viewer_accepts_sheet_preview(converter : ViewerConverter, options : ViewerFileOptions, result : ViewerConversion, renderer : BrowserRenderClient) -> Bool =
  #|(c,o,r,renderer) => typeof renderer.addView==='function' && c.progressiveXlsx===true && o?.progressivePreview===true && r.format==='xlsx' && r.provisional===true && r.stream!==undefined && r.pages>0

///|
extern "js" fn viewer_accepts_docx_preview(converter : ViewerConverter, options : ViewerFileOptions, result : ViewerConversion, renderer : BrowserRenderClient) -> Bool =
  #|(c,o,r,renderer) => ((r.previewKind==='docxPages' && c.progressiveDocx===true && o?.docxPreview?.view==='pages') || (r.previewKind==='docxBoth' && typeof c.detectDocx==='function' && o?.docxPreview?.view==='both' && typeof renderer.replace==='function' && typeof renderer.supportsDocxBoth==='function')) && o.progressivePreview===true && r.format==='docx' && r.provisional===true && r.stream!=null && r.pages>0 && typeof renderer.addPage==='function'

///|
extern "js" fn viewer_add_sheet(dom : ViewerDom, renderer : BrowserRenderClient, part : ViewerConversion, index : Int) -> @js_async.Promise[RenderValue] =
  #|async (dom,renderer,part,index) => {
  #| const raw=dom.manifest, view=raw.views[index], b=part.bdf;
  #| const single=await renderer.addView(view.id,b.buffer.slice(b.byteOffset,b.byteOffset+b.byteLength));
  #| return {...raw,views:raw.views.map((v,i)=>i===index?single.views[0]:v)};
  #|}

///|
extern "js" fn viewer_conversion_stream(result : ViewerConversion) -> Int32 =
  #|(result) => result.stream

///|
extern "js" fn viewer_conversion_page(
  converter : ViewerConverter,
  stream : Int32,
  page : Int32,
) -> @js_async.Promise[ViewerConversion] =
  #|(converter,stream,page) => converter.page(stream,page)

///|
extern "js" fn viewer_conversion_finish(
  converter : ViewerConverter,
  stream : Int32,
) -> @js_async.Promise[ViewerConversion] =
  #|(converter,stream) => converter.finish(stream)

///|
extern "js" fn viewer_conversion_close(
  converter : ViewerConverter,
  stream : Int32,
) -> Unit =
  #|(converter,stream) => {void converter.close?.(stream)?.catch(()=>{})}

///|
extern "js" fn viewer_renderer_add_page(
  renderer : BrowserRenderClient,
  view : String,
  page : Int32,
  result : ViewerConversion,
) -> @js_async.Promise[Unit] =
  #|(renderer,view,page,result) => {const b=result.bdf;return renderer.addPage(view,page,b.buffer.slice(b.byteOffset,b.byteOffset+b.byteLength))}

///|
extern "js" fn viewer_renderer_replace(
  renderer : BrowserRenderClient,
  result : ViewerConversion,
) -> @js_async.Promise[RenderValue] =
  #|async (renderer,result) => {const b=result.bdf;return renderer.replace({kind:'buffer',buffer:b.buffer.slice(b.byteOffset,b.byteOffset+b.byteLength)})}

///|
extern "js" fn viewer_password_none() -> CryptoCredential =
  #|() => undefined

///|
extern "js" fn viewer_progress(
  dom : ViewerDom,
  page : Int32,
  pages : Int32,
) -> Unit =
  #|(dom,page,pages) => dom.api.dispatchEvent(new CustomEvent('conversionprogress',{detail:{page,pages}}))

///|
extern "js" fn viewer_invalidate_page(
  dom : ViewerDom,
  view : String,
  index : Int32,
) -> Unit =
  #|(dom,view,index) => {dom.pageUpdates.add(JSON.stringify([view,index]));if(dom.view?.id!==view)return;const frame=dom.stage.querySelector(`div[data-bdf-page="${index}"]`),canvas=frame?.querySelector('canvas');if(canvas){canvas.dataset.contentRevision=String(Number(canvas.dataset.contentRevision??'0')+1);canvas.dataset.renderRequest=String(Number(canvas.dataset.renderRequest??'0')+1);canvas.dataset.contentUpdating='true';canvas.dataset.loaded='';delete frame.dataset.bdfContentReady;const selection=frame.ownerDocument.getSelection();if(selection?.rangeCount&&!selection.isCollapsed&&selection.getRangeAt(0).intersectsNode(frame))selection.removeAllRanges();frame.querySelector('.bdfTextLayer')?.remove()}}

///|
extern "js" fn viewer_reset_page_updates(dom : ViewerDom) -> Unit =
  #|(dom) => dom.pageUpdates.clear()

///|
extern "js" fn viewer_finish_page_update(
  dom : ViewerDom,
  view : String,
  index : Int32,
) -> Unit =
  #|(dom,view,index) => dom.pageUpdates.delete(JSON.stringify([view,index]))

///|
extern "js" fn viewer_reload_page(
  dom : ViewerDom,
  view : String,
  index : Int32,
  force : Bool,
  render : (ViewerCanvas) -> Unit,
) -> Unit =
  #|(dom,view,index,force,render) => {if(dom.view?.id!==view)return;const frame=dom.stage.querySelector(`div[data-bdf-page="${index}"]`),canvas=frame?.querySelector('canvas');if(canvas){canvas.dataset.contentRevision=String(Number(canvas.dataset.contentRevision??'0')+1);canvas.dataset.renderRequest=String(Number(canvas.dataset.renderRequest??'0')+1);canvas.dataset.loaded='';delete canvas.dataset.contentUpdating;delete frame.dataset.bdfContentReady;const selection=frame.ownerDocument.getSelection();if(selection?.rangeCount&&!selection.isCollapsed&&selection.getRangeAt(0).intersectsNode(frame))selection.removeAllRanges();frame.querySelector('.bdfTextLayer')?.remove();const area=dom.stage.getBoundingClientRect(),rect=frame.getBoundingClientRect();if(force||(rect.bottom>=area.top-600&&rect.top<=area.bottom+600))render(canvas);dom.selectionRecheck?.()}}

///|
extern "js" fn viewer_progressive(
  converter : ViewerConverter,
  options : ViewerFileOptions,
) -> Bool =
  #|(converter,options) => (converter.progressivePdf===true || converter.progressivePptx===true || converter.progressiveXdw===true || converter.progressiveXlsx===true || options?.docxPreview?.view==='pages' || (options?.docxPreview?.view==='both' && typeof converter.detectDocx==='function')) && options?.progressivePreview===true

///|
extern "js" fn viewer_preview_lock(dom : ViewerDom, locked : Bool) -> Unit =
  #|(dom,locked) => {dom.host.toggleAttribute('data-bdf-preview-pending',locked)}

///|
extern "js" fn viewer_preview_locked(dom : ViewerDom) -> Bool =
  #|dom => dom.host.hasAttribute('data-bdf-preview-pending')

///|
extern "js" fn viewer_preview_complete(
  options : ViewerFileOptions,
  result : ViewerConversion,
) -> Unit =
  #|(options,result) => options?.onPreviewComplete?.(result)

///|
extern "js" fn viewer_deliver_batch(options : ViewerFileOptions, result : ViewerConversion) -> Bool =
  #|(o,r) => {
  #| if(o?.docxPreview?.view!=='both' || r.format!=='docx' || r.provisional || typeof o.onBatchResult!=='function') return false;
  #| o.onBatchResult(r);
  #| return true;
  #|}

///|
extern "js" fn viewer_preview_failure(
  dom : ViewerDom,
  options : ViewerFileOptions,
  message : String,
) -> Unit =
  #|(dom,options,message) => options?.onPreviewFailure?.(dom.errors.get(message)??new Error(message))

///|
extern "js" fn viewer_wait_first_paint(
  dom : ViewerDom,
  active : () -> Bool,
) -> @js_async.Promise[Unit] =
  #|(dom,active) => new Promise((resolve,reject)=>{
  #|   const cleanup=()=>{observer.disconnect();dom.api.removeEventListener('error',fail);if(dom.cancelPaint===done)dom.cancelPaint=null};
  #|   const done=()=>{cleanup();resolve()};
  #|   const fail=e=>{cleanup();reject(e.detail)};
  #|   const check=()=>{if(!active() || dom.pageFrames.get(0)?.querySelector('canvas')?.dataset.loaded==='ready')done()};
  #|   const observer=new MutationObserver(check);
  #|   observer.observe(dom.stage,{subtree:true,childList:true,attributes:true,attributeFilter:['data-loaded']});
  #|   dom.api.addEventListener('error',fail);dom.cancelPaint=done;check();
  #| })

///|
extern "js" fn viewer_cancel_preview(dom : ViewerDom) -> Unit =
  #|dom => {
  #| dom.host.removeAttribute("data-bdf-sheet-preview");dom.readySheets=null;dom.finalLayoutChanged?.();
  #| dom.cancelPaint?.();
  #| dom.removePreviewAbort?.();
  #| const pending=dom.previewOptions;dom.previewOptions=null;
  #| pending?.onPreviewFailure?.(new DOMException("Preview superseded","AbortError"));
  #|}

///|
extern "js" fn viewer_register_preview(
  dom : ViewerDom,
  options : ViewerFileOptions,
  abort : () -> Unit,
) -> Unit =
  #|(dom,options,abort) => {
  #|   dom.previewOptions=options;
  #|   const signal=options?.signal;
  #|   if(signal){
  #|     signal.addEventListener('abort',abort,{once:true});
  #|     dom.removePreviewAbort=()=>{signal.removeEventListener('abort',abort);dom.removePreviewAbort=null};
  #|     if(signal.aborted)abort();
  #|   }
  #| }

///|
extern "js" fn viewer_clear_preview(dom : ViewerDom) -> Unit =
  #|dom => {dom.removePreviewAbort?.();dom.previewOptions=null}

///|
extern "js" fn viewer_drop_preview_selection(dom : ViewerDom) -> Unit =
  #|dom => {const selection=dom.host.ownerDocument.getSelection();if(selection?.rangeCount&&selection.getRangeAt(0).intersectsNode(dom.stage))selection.removeAllRanges()}

///|
extern "js" fn viewer_refresh_final_layers(
  dom : ViewerDom,
  render : (Int32, ViewerCanvas) -> @js_async.Promise[Unit],
) -> @js_async.Promise[Unit] =
  #|async (dom,render) => {
  #| const stage=dom.stage, doc=stage.ownerDocument;
  #| let wake, endLayout;
  #| const layoutChanged=new Promise(resolve=>{endLayout=resolve});
  #| const changed=()=>{dom.finalLayoutChanged=null;wake?.();endLayout()};
  #| const drawable=()=>stage.isConnected && !doc.hidden && stage.clientWidth>0 && stage.clientHeight>0;
  #| const waitForViewport=()=>new Promise(resolve=>{
  #|   const check=()=>{if(drawable())wake?.()};
  #|   const resize=new ResizeObserver(check);
  #|   wake=()=>{
  #|     resize.disconnect();
  #|     doc.removeEventListener('visibilitychange',check);
  #|     wake=null;
  #|     resolve();
  #|   };
  #|   resize.observe(stage);
  #|   doc.addEventListener('visibilitychange',check);
  #|   check();
  #| });
  #| const intersects=(box,area)=>box.width>0 && box.height>0 &&
  #|   box.bottom>area.top && box.top<area.bottom && box.right>area.left && box.left<area.right;
  #| dom.finalLayoutChanged=changed;
  #| const ready=(frame,canvas)=>canvas.dataset.loaded==='ready' && frame.dataset.bdfContentReady==='true';
  #| const invalidate=(frame,canvas)=>{
  #|   canvas.dataset.contentRevision=String(Number(canvas.dataset.contentRevision??0)+1);
  #|   canvas.dataset.renderRequest=String(Number(canvas.dataset.renderRequest??0)+1);
  #|   canvas.dataset.loaded='';
  #|   delete frame.dataset.bdfContentReady;
  #|   frame.querySelector('.bdfTextLayer')?.remove();
  #| };
  #| try {
  #|   for(const frame of dom.pageFrames.values()) {
  #|     const canvas=frame.querySelector('canvas');
  #|     if(canvas)invalidate(frame,canvas);
  #|   }
  #|   // A resize or scroll can expose another page while bitmaps are in flight.
  #|   while(dom.finalLayoutChanged===changed) {
  #|     if(!drawable()){
  #|       await waitForViewport();
  #|       continue;
  #|     }
  #|     const area=stage.getBoundingClientRect(), pending=[];
  #|     for(const [index,frame] of dom.pageFrames) {
  #|       const box=frame.getBoundingClientRect(), canvas=frame.querySelector('canvas');
  #|       if(!intersects(box,area) || !canvas || ready(frame,canvas))continue;
  #|       // Take ownership if the intersection observer already started this canvas.
  #|       if(canvas.dataset.loaded)invalidate(frame,canvas);
  #|       pending.push(render(index,canvas).then(()=>{
  #|         const current=frame.getBoundingClientRect(), viewport=dom.stage.getBoundingClientRect();
  #|         if(dom.finalLayoutChanged===changed && drawable() && canvas.isConnected &&
  #|             intersects(current,viewport) && !ready(frame,canvas))throw new Error('Final PDF page '+(index+1)+' is unavailable');
  #|       }));
  #|     }
  #|     if(!pending.length)return;
  #|     await Promise.race([Promise.all(pending),layoutChanged]);
  #|   }
  #| } finally {
  #|   if(dom.finalLayoutChanged===changed)dom.finalLayoutChanged=null;
  #| }
  #|}

///|
/// Final replacement invalidates even nearby pages outside the viewport.
/// They can stay inside the observer's preload margin across a page turn.
extern "js" fn viewer_reobserve_pending_pages(dom : ViewerDom) -> Unit =
  #|dom => {
  #| for(const frame of dom.pageFrames.values()){
  #|   if(frame.querySelector('canvas')?.dataset.loaded!==''){
  #|     continue;
  #|   }
  #|   dom.observer.unobserve(frame);
  #|   dom.observer.observe(frame);
  #| }
  #|}

///|
priv struct ViewerStream {
  converter : ViewerConverter
  id : Int32
}

///|
fn ViewerController::cancel_stream(self : ViewerController) -> Unit {
  viewer_cancel_preview(self.dom)
  viewer_preview_lock(self.dom, false)
  viewer_reset_page_updates(self.dom)
  if self.active_stream is Some(stream) {
    self.active_stream = None
    viewer_conversion_close(stream.converter, stream.id)
  }
}

///|
async fn ViewerController::open_file(
  self : ViewerController,
  converter : ViewerConverter,
  data : ViewerFileData,
  options : ViewerFileOptions,
) -> RenderValue {
  self.document_serial += 1
  let serial = self.document_serial
  self.cancel_stream()
  let progressive = viewer_progressive(converter, options)
  viewer_preview_lock(self.dom, progressive)
  if progressive {
    viewer_register_preview(self.dom, options, () => {
      if serial == self.document_serial {
        self.document_serial += 1
        self.cancel_stream()
      }
    })
  }
  errdefer (if serial == self.document_serial {
    viewer_preview_lock(self.dom, self.provisional_document)
    viewer_clear_preview(self.dom)
  })
  let streaming = viewer_converter_streams(converter)
  let result = viewer_remember(
    self.dom,
    viewer_convert(converter, data, options, streaming, self.renderer, () => serial == self.document_serial),
  ).wait()
  if serial != self.document_serial {
    if viewer_conversion_has_stream(result) {
      viewer_conversion_close(converter, viewer_conversion_stream(result))
    }
    return render_null()
  }
  errdefer (if viewer_conversion_has_stream(result) {
    viewer_conversion_close(converter, viewer_conversion_stream(result))
  })
  let preview_kind = viewer_sheet_preview_kind(result)
  let sheets = preview_kind == "sheetViews" && viewer_accepts_sheet_preview(converter, options, result, self.renderer)
  let word = (preview_kind == "docxPages" || preview_kind == "docxBoth") && viewer_accepts_docx_preview(converter, options, result, self.renderer)
  if preview_kind != "" && !sheets && !word {
    raise BadFormat("bdf: unsupported preview response")
  }
  let provisional = progressive && viewer_conversion_provisional(result, converter)
  self.provisional_document = provisional
  viewer_sheet_availability(self.dom,sheets)
  let manifest = self.open_source(
    viewer_conversion_source(result),
    viewer_password_none(),
    serial,
  )
  if serial != self.document_serial {
    if viewer_conversion_has_stream(result) {
      viewer_conversion_close(converter, viewer_conversion_stream(result))
    }
    return render_null()
  }
  let pages = viewer_conversion_pages(result)
  if streaming && pages > 0 && viewer_conversion_has_stream(result) && (!progressive || provisional) {
    let stream = viewer_conversion_stream(result)
    self.active_stream = Some({ converter, id: stream, })
    viewer_callback_ignore(
      @js_async.Promise::from_async(() => {
        self.fill_pages(
          converter,
          stream,
          pages,
          viewer_raw_first_view(manifest),
          serial,
          progressive,
          sheets,
          word,
          options,
        )
      }),
    )
  } else if progressive {
    if viewer_conversion_has_stream(result) {
      viewer_conversion_close(converter, viewer_conversion_stream(result))
    }
    viewer_preview_lock(self.dom, false)
    viewer_clear_preview(self.dom)
    if !viewer_deliver_batch(options, result) {
      viewer_preview_complete(options, result)
      viewer_dom_event(self.dom, "conversiondone", manifest)
    }
  }
  manifest
}

///|
async fn ViewerController::fill_pages(
  self : ViewerController,
  converter : ViewerConverter,
  stream : Int32,
  pages : Int32,
  view_id : String,
  serial : Int32,
  progressive : Bool,
  sheets : Bool,
  word : Bool,
  options : ViewerFileOptions,
) -> Unit {
  if view_id == "" {
    self.cancel_stream()
    return
  }
  defer {
    if serial == self.document_serial &&
      self.active_stream is Some(active) &&
      active.id == stream {
      self.active_stream = None
    }
    viewer_conversion_close(converter, stream)
  }
  try {
    for page in 0..<pages {
      if serial != self.document_serial {
        return
      }
      let part = viewer_remember(
        self.dom,
        viewer_conversion_page(converter, stream, page),
      ).wait()
      if serial != self.document_serial {
        return
      }
      if sheets {
        let raw = viewer_remember(self.dom, viewer_add_sheet(self.dom, self.renderer, part, page)).wait()
        if serial != self.document_serial { return }
        self.manifest = Some(@core.parse_manifest(viewer_raw_string(raw)))
        viewer_dom_manifest(self.dom,raw)
        viewer_sheet_available(self.dom, raw, page)
        viewer_progress(self.dom,page,pages)
        if page == 0 {
          self.set_view(view_id)
          viewer_remember(self.dom, viewer_wait_sheet(self.dom, false, () => serial == self.document_serial)).wait()
        }
        continue
      }
      viewer_invalidate_page(self.dom, view_id, page)
      {
        errdefer (if serial == self.document_serial {
          self.reload_stream_page(view_id, page)
        })
        viewer_remember(
          self.dom,
          viewer_renderer_add_page(self.renderer, view_id, page, part),
        ).wait()
      }
      if serial != self.document_serial {
        return
      }
      self.find_stale = true
      self.reload_stream_page(view_id, page, force=progressive && page == 0)
      if progressive && page == 0 {
        viewer_remember(
          self.dom,
          if word { viewer_wait_visible_canvas(self.dom, false, () => self.document_serial == serial, true) } else { viewer_wait_first_paint(self.dom, () => self.document_serial == serial) },
        ).wait()
        if serial != self.document_serial {
          return
        }
      }
      viewer_progress(self.dom, page, pages)
    }
    if serial != self.document_serial {
      return
    }
    let whole = viewer_remember(
      self.dom,
      viewer_conversion_finish(converter, stream),
    ).wait()
    if serial != self.document_serial {
      return
    }
    let raw = viewer_remember(
      self.dom,
      viewer_renderer_replace(self.renderer, whole),
    ).wait()
    if serial == self.document_serial {
      viewer_sheet_availability(self.dom,false)
      self.manifest = Some(@core.parse_manifest(viewer_raw_string(raw)))
      viewer_dom_manifest(self.dom, raw)
      if self.current is Some(current) {
        let mut updated : @core.View? = None
        if self.manifest is Some(manifest) {
          for view in manifest.views {
            if view.id == current.id {
              updated = Some(view)
              break
            }
          }
        }
        self.current = updated
        viewer_dom_set_view(self.dom, current.id)
      }
      if progressive {
        viewer_drop_preview_selection(self.dom)
        while serial == self.document_serial {
          guard self.current is Some(view) else { break }
          let generation = self.generation
          if sheets && view.kind == "sheet" {
            viewer_preserve_scroll(self.dom, () => self.draw())
            viewer_remember(self.dom,viewer_wait_sheet(self.dom,true,() => serial == self.document_serial)).wait()
            if serial != self.document_serial { return }
            if self.current is Some(current) && current.kind == "sheet" { break }
            continue
          }
          viewer_refresh_final_layers(self.dom, (index, canvas) => {
            @js_async.Promise::from_async(() => {
              self.render_page(view, index, canvas, generation, require_content=true)
            })
          }).wait() catch {
            error => {
              if serial == self.document_serial && generation == self.generation {
                raise error
              }
              viewer_forget_error(self.dom, error.to_string())
            }
          }
          if generation == self.generation { break }
        }
        if serial != self.document_serial {
          return
        }
        if word { viewer_reobserve_pending_pages(self.dom) }
        self.provisional_document = false
        viewer_preview_lock(self.dom, false)
        viewer_clear_preview(self.dom)
        viewer_preview_complete(options, whole)
      }
      viewer_dom_event(self.dom, "conversiondone", raw)
      if self.find_hits is Some(_) && self.find_query != "" && self.find_stale {
        let query = self.find_query
        viewer_callback_ignore(
          @js_async.Promise::from_async(() => self.research_background(query)),
        )
      }
    }
  } catch {
    error =>
      if serial == self.document_serial {
        if progressive {
          viewer_clear_preview(self.dom)
          viewer_preview_failure(self.dom, options, error.to_string())
        }
        viewer_dom_failure(self.dom, error.to_string())
      } else {
        viewer_forget_error(self.dom, error.to_string())
      }
  }
}

///|
fn ViewerController::reload_stream_page(
  self : ViewerController,
  view_id : String,
  page : Int32,
  force~ : Bool = false,
) -> Unit {
  viewer_finish_page_update(self.dom, view_id, page)
  if self.current is Some(view) && view.id == view_id {
    viewer_reload_page(self.dom, view_id, page, force, canvas => {
      viewer_callback_ignore(
        @js_async.Promise::from_async(() => {
          self.render_page(view, page, canvas, self.generation)
        }),
      )
    })
  }
}

///|
extern "js" fn viewer_sheet_availability(dom : ViewerDom, pending : Bool) -> Unit =
  #|(dom,pending) => {dom.readySheets=pending?new Set():null;if(pending)dom.host.setAttribute('data-bdf-sheet-preview','0');else dom.host.removeAttribute('data-bdf-sheet-preview')}

///|
extern "js" fn viewer_sheet_available(dom : ViewerDom, raw : RenderValue, index : Int) -> Unit =
  #|(dom,raw,index) => {dom.readySheets?.add(raw.views[index].id);dom.host.setAttribute('data-bdf-sheet-preview',String(index+1))}

///|
extern "js" fn viewer_sheet_selectable(dom : ViewerDom, id : String) -> Bool =
  #|(dom,id) => !dom.readySheets || dom.readySheets.has(id) || dom.manifest?.views[0]?.id===id
