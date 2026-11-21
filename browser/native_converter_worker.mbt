///|
extern "js" fn native_converter_data(request : ConverterRequest) -> Bytes =
  #|(request) => new Uint8Array(request.data)

///|
extern "js" fn native_converter_option(
  request : ConverterRequest,
  name : String,
) -> String =
  #|(request,name) => typeof request.options?.[name]==='string'?request.options[name]:''

///|
extern "js" fn native_converter_param(
  request : ConverterRequest,
  name : String,
) -> String =
  #|(request,name) => {const v=request.options?.params?.[name];return ['string','number','boolean'].includes(typeof v)?String(v):''}

///|
/// Whether a file name carries the extension of a format the Worker knows
/// about, dispatched or not. CSV content detection must not claim such a name:
/// a CSV-looking file called `score.musicxml` is a MusicXML file the Worker
/// cannot convert, not a table. The extensions of the formats dropped from the
/// porting scope stay here for that reason alone; they are neither registered
/// nor dispatched.
extern "js" fn native_known_named_format(name : String) -> Bool =
  #|(name) => /\.(?:mid|midi|smf|kar|rmi|xlsx|xlsm|xltx|xltm|dxf|drawio|dio|docx|docm|dotx|dotm|cgm|cgz|pptx|pptm|ppsx|ppsm|potx|potm|plt|hpgl|hgl|hpg|hp2|rtl|p21|p2z|sfc|jww|kicad_sch|kicad_pcb|kicad_pro|pdf|mhtml|mht|parquet|parq|pqt|ttf|otf|ttc|otc|woff|woff2|musicxml|mxl|mml|epub|gbr|ger|gtl|gbl|gto|gbo|gts|gbs|gtp|gbp|gko|gml|gm1|g1|g2|g3|g4|gp1|gp2|pho|art|cmp|sol|plc|pls|stc|sts|crc|crs|drl|drd|xln|exc|zip)$/i.test(name)

///|
/// The format a file name's extension names, for the inputs no detector
/// claims. Upstream registers these extensions on the Office converters, so a
/// macro-enabled or template package keeps converting when its content is not
/// recognized. The extensions of the formats dropped from the porting scope
/// are deliberately absent.
fn native_named_office_format(lower : String) -> String {
  let named = (extensions : Array[String]) =>
    extensions.iter().any((ext) => lower.has_suffix(ext))
  if named([".xlsx", ".xlsm", ".xltx", ".xltm"]) {
    "xlsx"
  } else if named([".docx", ".docm", ".dotx", ".dotm"]) {
    "docx"
  } else if named([".pptx", ".pptm", ".ppsx", ".ppsm", ".potx", ".potm"]) {
    "pptx"
  } else {
    ""
  }
}

///|
extern "js" fn native_converter_formats(request : ConverterRequest) -> Unit =
  #|(request) => self.postMessage({id:0,ok:true,progressivePdf:true,progressivePptx:true,progressiveXdw:true,progressiveXlsx:true,progressiveDocx:true,progressiveDocxBoth:true,formats:[{name:'csv',description:'CSV or TSV (comma-, tab-, semicolon- or bar-separated values)',extensions:['.csv','.tsv','.tab']},{name:'xlsx',description:'Excel workbook (styled worksheets, drawings, charts and chart sheets)',extensions:['.xlsx','.xlsm','.xltx','.xltm']},{name:'docx',description:'Word document (flow and scroll views, tables, columns)',extensions:['.docx','.docm','.dotx','.dotm']},{name:'pptx',description:'PowerPoint presentation (slides, master/layout layers, charts, Office Math)',extensions:['.pptx','.pptm','.ppsx','.ppsm','.potx','.potm']},{name:'font',description:'Font file (TrueType, OpenType, WOFF)',extensions:['.ttf','.otf','.ttc','.otc','.woff','.woff2']},{name:'pdf',description:'PDF document (checked subset)',extensions:['.pdf']},{name:'image',description:'Image stored as it is: PNG, JPEG, GIF, WebP, AVIF, BMP, ICO or SVG',extensions:['.png','.apng','.jpg','.jpeg','.jpe','.jfif','.gif','.webp','.avif','.bmp','.ico','.svg']},{name:'ai',description:'Adobe Illustrator artwork',extensions:['.ai']},{name:'tiff',description:'TIFF image, one page or more',extensions:['.tif','.tiff']},{name:'psd',description:'Photoshop document',extensions:['.psd','.psb']},{name:'emf',description:'Windows metafile',extensions:['.emf','.wmf']},{name:'xdw',description:'DocuWorks document (vector and scanned pages with annotations; binder .xbd)',extensions:['.xdw','.xbd']},{name:'idml',description:'InDesign document (IDML)',extensions:['.idml']},{name:'visio',description:'Visio drawing',extensions:['.vsdx','.vsdm','.vstx','.vstm']},{name:'markdown',description:'Markdown document (CommonMark/GFM scroll and pages views)',extensions:['.md','.markdown','.mdown','.mkd','.mdx']},{name:'html',description:'HTML document (reader mode)',extensions:['.html','.htm','.xhtml']},{name:'audio',description:'Audio file (MP3, AAC, M4A, FLAC, Ogg Vorbis/Opus, WAV, AIFF)',extensions:['.mp3','.m4a','.m4b','.m4p','.aac','.flac','.ogg','.oga','.opus','.spx','.wav','.wave','.aif','.aiff','.aifc']},{name:'hpgl',description:'HP-GL/2 plot file (PCL/HP RTL raster not supported)',extensions:['.plt','.hpgl','.hgl','.hpg','.hp2','.rtl']},{name:'jww',description:'Jw_cad drawing',extensions:['.jww']},{name:'dxf',description:'AutoCAD DXF drawing (text and binary; model space)',extensions:['.dxf']},{name:'sxf',description:'SXF drawing (SFC; P21/P2Z not yet supported)',extensions:['.sfc','.p21','.p2z']},{name:'cgm',description:'Computer Graphics Metafile (binary)',extensions:['.cgm','.cgz']},{name:'drawio',description:'draw.io diagram (practical shape subset)',extensions:['.drawio','.dio','.drawio.svg','.drawio.png']},{name:'parquet',description:'Apache Parquet table',extensions:['.parquet','.parq','.pqt']}]})

///|
/// A plain JavaScript array of strings. A MoonBit `Array[String]` reaches
/// JavaScript as a `{buf, len}` object, so a reply that crosses the Worker
/// boundary must carry a real array: the page reads `warnings` as a list.
#external
priv type NativeWarnings

///|
extern "js" fn native_warnings_new() -> NativeWarnings =
  #|() => []

///|
extern "js" fn native_warnings_push(
  warnings : NativeWarnings,
  warning : String,
) -> Unit =
  #|(warnings,warning) => { warnings.push(warning) }

///|
/// The reply form of a warning list: a JavaScript array of strings.
fn native_warnings(warnings : Array[String]) -> NativeWarnings {
  let list = native_warnings_new()
  for warning in warnings {
    native_warnings_push(list, warning)
  }
  list
}

///|
extern "js" fn native_converter_result_list(
  request : ConverterRequest,
  data : Bytes,
  format : String,
  summary : String,
  warnings : NativeWarnings,
  opened : Bool,
) -> Unit =
  #|(request,bdf,format,summary,warnings,opened) => {const result={bdf,format,summary,warnings,protected:false};if(opened)result.pages=0;self.postMessage({id:Number(request.id),ok:true,result},[bdf.buffer])}

///|
fn native_converter_result(
  request : ConverterRequest,
  data : Bytes,
  format : String,
  summary : String,
  warnings : Array[String],
  opened : Bool,
) -> Unit {
  native_converter_result_list(
    request,
    data,
    format,
    summary,
    native_warnings(warnings),
    opened,
  )
}

///|
extern "js" fn native_converter_error(
  request : ConverterRequest,
  message : String,
  code : String,
) -> Unit =
  #|(request,error,code) => self.postMessage({id:Number(request.id),ok:false,error,...(code?{code}:{})})

///|
extern "js" fn native_converter_page_result(
  request : ConverterRequest,
  data : Bytes,
) -> Unit =
  #|(request,bdf) => self.postMessage({id:Number(request.id),ok:true,result:{bdf,warnings:[]}},[bdf.buffer])

///|
extern "js" fn native_converter_stream_open_list(
  request : ConverterRequest,
  bdf : Bytes,
  format : String,
  summary : String,
  warnings : NativeWarnings,
  pages : Int32,
  stream_id : Int32,
  provisional : Bool,
) -> Unit =
  #|(request,bdf,format,summary,warnings,pages,stream_id,provisional) => {const result={bdf,format,summary,warnings,protected:false,pages,stream:Number(stream_id)};if(provisional)result.provisional=true;if(provisional&&format==='docx')result.previewKind=request.options?.docxPreview?.view==='both'?'docxBoth':'docxPages';if(provisional&&format==='xlsx')result.previewKind='sheetViews';self.postMessage({id:Number(request.id),ok:true,result})}

///|
fn native_converter_stream_open(
  request : ConverterRequest,
  bdf : Bytes,
  format : String,
  summary : String,
  warnings : Array[String],
  pages : Int32,
  stream_id : Int32,
  provisional~ : Bool = false,
) -> Unit {
  native_converter_stream_open_list(
    request,
    bdf,
    format,
    summary,
    native_warnings(warnings),
    pages,
    stream_id,
    provisional,
  )
}

///|
extern "js" fn native_converter_request_page(
  request : ConverterRequest,
) -> Int32 =
  #|(request) => Number(request.index)||0

///|
priv struct NativeStream {
  bdf : Bytes
  pages : Int32
  format : String
  summary : String
  warnings : Array[String]
}

///|
priv struct NativePdfStream {
  session : @pdf.PdfSession
  indices : Array[Int]
  selection : String
}

///|
priv struct NativeConverterState {
  pdf_streams : Map[Int, NativePdfStream]
  sheet_streams : Map[Int, (@xlsx.XlsxSession, Bool)]
  docx_streams : Map[Int, (@docx.DocxPreview, Bool)]
  xdw_streams : Map[Int, @xdw.XdwSession]
  pptx_streams : Map[Int, @pptx.PptxSession]
  mut ready : Bool
  streams : Map[Int32, NativeStream]
  mut next_stream : Int32
}

///|
async fn NativeConverterState::dispatch(
  self : NativeConverterState,
  request : ConverterRequest,
) -> Unit {
  let kind = converter_request_type(request)
  if kind == "init" {
    self.ready = true
    native_converter_formats(request)
    return
  }
  if !self.ready {
    converter_reply_error(request, "converter is not ready")
    return
  }
  if kind == "detectDocx" {
    let data = native_converter_data(request)
    // A package can contain multiple Office parts. Preserve dispatch priority.
    native_reply_detect_docx(request, @docx.detect(data) && @ai.kind(data) == "" &&
      !@visio.detect(data) && !@idml.detect(data) && !@pdf.detect(data))
    return
  }
  if kind == "close" {
    let id = converter_request_stream(request)
    self.pdf_streams.remove(id)
    self.sheet_streams.remove(id)
    self.docx_streams.remove(id)
    self.xdw_streams.remove(id)
    self.pptx_streams.remove(id)
    self.streams.remove(id)
    converter_reply_value(request, converter_null_value())
    return
  }
  if kind == "finish" {
    let id = converter_request_stream(request)
    if self.pdf_streams.get(id) is Some(pdf) {
      self.pdf_streams.remove(id)
      let whole = pdf.session.finish() catch {
        @pdf.PdfFailure(message) => { native_converter_error(request, "pdf: " + message, ""); return }
      }
      let (bdf, _) = native_select_pages_spec(pdf.selection, whole.bdf, whole.pages)
      native_converter_result(request, bdf, "pdf", whole.summary, whole.warnings, false)
      return
    }
    if self.sheet_streams.get(id) is Some((session, has_font)) {
      self.sheet_streams.remove(id)
      let result = session.finish() catch {
        error => { native_xlsx_error(request, error); return }
      }
      native_xlsx_result(request, result, has_font, false)
      return
    }
    if self.docx_streams.get(id) is Some((session, both)) {
      self.docx_streams.remove(id)
      let result = (if both { session.finish_both() } else { session.finish() }) catch {
        error => { native_converter_error(request, error.to_string(), ""); return }
      }
      native_converter_result(request, result.bdf, "docx", result.summary, result.warnings, false)
      return
    }
    if self.xdw_streams.get(id) is Some(session) {
      self.xdw_streams.remove(id)
      let whole = session.finish() catch {
        error => { native_converter_error(request, error.to_string(), ""); return }
      }
      native_converter_result(request, whole.bdf, "xdw", whole.summary, whole.warnings, false)
      return
    }
    if self.pptx_streams.get(id) is Some(session) {
      self.pptx_streams.remove(id)
      let result = session.finish() catch {
        error => {
          native_pptx_error(request, error)
          return
        }
      }
      native_converter_result(
        request, result.bdf, "pptx", result.summary, result.warnings, false,
      )
      return
    }
    match self.streams.get(id) {
      Some(stream) =>
        native_converter_result(
          request,
          Bytes::makei(stream.bdf.length(), i => stream.bdf[i]),
          stream.format,
          stream.summary,
          stream.warnings,
          false,
        )
      None =>
        converter_reply_error(
          request,
          "no conversion " + converter_stream_name(request),
        )
    }
    return
  }
  if kind == "page" {
    let id = converter_request_stream(request)
    if self.pdf_streams.get(id) is Some(pdf) {
      guard pdf.indices.get(native_converter_request_page(request)) is Some(i) else {
        converter_reply_error(request, "invalid PDF page index")
        return
      }
      let bdf = pdf.session.page(i) catch {
        @pdf.PdfFailure(message) => {
          self.pdf_streams.remove(id)
          native_converter_error(request, "pdf: " + message, "")
          return
        }
      }
      native_converter_page_result(request, bdf)
      return
    }
    if self.sheet_streams.get(id) is Some((session, _)) {
      let index = native_converter_request_page(request)
      guard index >= 0 && index < session.pages() else {
        converter_reply_error(request, "invalid XLSX sheet index")
        return
      }
      let bdf = session.page(index) catch {
        error => { self.sheet_streams.remove(id); native_xlsx_error(request,error); return }
      }
      native_converter_page_result(request,bdf)
      return
    }
    if self.docx_streams.get(id) is Some((session, _)) {
      let i = native_converter_request_page(request)
      guard i >= 0 && i < session.pages() else {
        converter_reply_error(request, "invalid Word page index")
        return
      }
      let part = session.page(i) catch {
        error => { self.docx_streams.remove(id); native_converter_error(request, error.to_string(), ""); return }
      }
      native_converter_page_result(request, part)
      return
    }
    if self.xdw_streams.get(id) is Some(session) {
      let index = native_converter_request_page(request)
      guard index >= 0 && index < session.pages() else {
        converter_reply_error(request, "invalid XDW page index")
        return
      }
      let bdf = session.page(index) catch {
        error => { self.xdw_streams.remove(id); native_converter_error(request, error.to_string(), ""); return }
      }
      native_converter_page_result(request, bdf)
      return
    }
    if self.pptx_streams.get(id) is Some(session) {
      let index = native_converter_request_page(request)
      guard index >= 0 && index < session.pages() else {
        converter_reply_error(request, "invalid PowerPoint slide index")
        return
      }
      let bdf = session.page(index) catch {
        error => {
          self.pptx_streams.remove(id)
          native_pptx_error(request, error)
          return
        }
      }
      native_converter_page_result(request, bdf)
      return
    }
    match self.streams.get(id) {
      Some(stream) => {
        let index = native_converter_request_page(request).to_int64() + 1L
        let bdf = @core.select_pages(stream.bdf, [index]) catch {
          _ => stream.bdf
        }
        native_converter_page_result(request, bdf)
      }
      None =>
        converter_reply_error(
          request,
          "no conversion " + converter_stream_name(request),
        )
    }
    return
  }
  if kind != "convert" && kind != "open" {
    converter_reply_error(request, "unknown request " + kind)
    return
  }
  // Validate before selecting a format, even when it ignores page selection.
  ignore(@convert.parse_pages(native_converter_option(request, "pages"))) catch {
    @convert.InvalidInput(detail) => {
      native_converter_error(request, kind + ": pages: " + detail, "")
      return
    }
    error => {
      native_converter_error(
        request,
        kind + ": pages: " + error.to_string(),
        "",
      )
      return
    }
  }
  let url = native_converter_option(request, "fonts")
  let font_files = native_font_files_read(request)
  let font_files_error = native_font_files_error(font_files)
  if font_files_error != "" {
    native_converter_error(request, font_files_error, "")
    return
  }
  let font_file_count = native_font_files_count(font_files)
  if url != "" && font_file_count > 0 {
    native_converter_error(
      request,
      "fonts: options.fonts and options.fontFiles cannot both be set",
      "",
    )
    return
  }
  // Byte mode never fetches: the supplied files are the whole font database.
  // URL mode keeps the existing directory loader and its cache.
  let mut font_selected = false
  let database = if font_file_count > 0 {
    let db = @fontdb.Database::new()
    let seen_names : Map[String, Bool] = Map([])
    let seen_selectors : Map[String, Bool] = Map([])
    for index in 0..<font_file_count {
      let name = native_font_files_name(font_files, index)
      // The database keys faces by source name, so a repeated name would
      // silently drop the later file. Reject it instead of choosing one.
      if seen_names.contains(name) {
        native_converter_error(
          request,
          "fontFiles[" + index.to_string() + "]: duplicate name",
          "",
        )
        return
      }
      seen_names[name] = true
      let bytes = native_font_files_bytes(font_files, index)
      let face_count = @sfnt.face_count(bytes)
      // `Database::add_file` refuses collections above 256 faces. Check the
      // header first so the caller gets a specific diagnostic instead of the
      // generic "no usable font face" that a zero result would produce.
      if face_count > 256 {
        native_converter_error(
          request,
          "fontFiles[" + index.to_string() + "]: collection has more than 256 faces",
          "",
        )
        return
      }
      // A collection header must actually contain one offset per claimed
      // face. Reject a truncated header before parsing any face.
      if bytes.has_prefix(b"ttcf") && 12 + face_count * 4 > bytes.length() {
        native_converter_error(
          request,
          "fontFiles[" + index.to_string() + "]: malformed font collection",
          "",
        )
        return
      }
      let selector = native_font_files_postscript_name(font_files, index)
      if selector == "" {
        // No selector: keep the explicit file-mode behaviour of loading every
        // readable face in the file or collection.
        let before = db.faces().length()
        if db.add_file(name, bytes) == 0 {
          native_converter_error(
            request,
            "fontFiles[" + index.to_string() + "]: no usable font face",
            "",
          )
          return
        }
        let faces = db.faces()
        for new_index in before..<faces.length() {
          let candidate = faces[new_index]
          for old_index in 0..<before {
            let existing = faces[old_index]
            if existing.index == candidate.index &&
              existing.font.data().length() == candidate.font.data().length() &&
              existing.font.data() == candidate.font.data() {
              native_converter_error(
                request,
                "fontFiles[" + index.to_string() + "]: face already added",
                "",
              )
              return
            }
          }
        }
      } else {
        font_selected = true
        if seen_selectors.contains(selector) {
          native_converter_error(
            request,
            "fontFiles[" + index.to_string() + "]: duplicate postscriptName",
            "",
          )
          return
        }
        seen_selectors[selector] = true
        let mut matched : @sfnt.Font? = None
        let mut matched_index = -1
        let mut matches = 0
        for face_index in 0..<face_count {
          match (Some(@sfnt.parse(bytes, index=face_index)) catch { _ => None }) {
            Some(font) =>
              if font.postscript_name() == selector {
                matches += 1
                matched = Some(font)
                matched_index = face_index
              }
            None => ()
          }
        }
        if matches == 0 {
          native_converter_error(
            request,
            "fontFiles[" + index.to_string() + "]: postscriptName matches no face",
            "",
          )
          return
        }
        if matches > 1 {
          native_converter_error(
            request,
            "fontFiles[" + index.to_string() + "]: postscriptName matches multiple faces",
            "",
          )
          return
        }
        let font = matched.unwrap()
        for existing in db.faces() {
          if existing.index == matched_index &&
            existing.font.data().length() == font.data().length() &&
            existing.font.data() == font.data() {
            native_converter_error(
              request,
              "fontFiles[" + index.to_string() + "]: face already added",
              "",
            )
            return
          }
        }
        let before = db.faces().length()
        db.add(name, matched_index, font)
        if db.faces().length() == before {
          native_converter_error(
            request,
            "fontFiles[" + index.to_string() + "]: no usable font face",
            "",
          )
          return
        }
      }
    }
    Some(db)
  } else if url == "" {
    None
  } else {
    let directory = native_font_directory(url).wait()
    if !native_font_directory_ok(directory) {
      native_converter_error(
        request,
        native_font_directory_error(directory),
        "",
      )
      return
    }
    let db = @fontdb.Database::new()
    for index in 0..<native_font_directory_count(directory) {
      ignore(
        db.add_file(
          native_font_directory_name(directory, index),
          native_font_directory_bytes(directory, index),
        ),
      )
    }
    Some(db)
  }
  let format = native_converter_option(request, "format")
  if format != "" &&
    format != "image" &&
    format != "csv" &&
    format != "xlsx" &&
    format != "docx" &&
    format != "pptx" &&
    format != "font" &&
    format != "pdf" &&
    format != "ai" &&
    format != "tiff" &&
    format != "psd" &&
    format != "emf" &&
    format != "xdw" &&
    format != "idml" &&
    format != "visio" &&
    format != "markdown" &&
    format != "html" &&
    format != "audio" &&
    format != "hpgl" &&
    format != "jww" &&
    format != "dxf" &&
    format != "sxf" &&
    format != "cgm" &&
    format != "drawio" &&
    format != "parquet" {
    native_converter_error(request, "unknown format \"" + format + "\"", "")
    return
  }
  let name = native_converter_option(request, "name")
  let data = native_converter_data(request)
  let head = data[:if data.length() < 1024 { data.length() } else { 1024 }].to_owned()
  if format == "ai" || (format == "" && @ai.kind(data) != "") {
    native_convert_ai(self, request, data, kind == "open")
    return
  }
  if format == "visio" || (format == "" && @visio.detect(data)) {
    native_convert_visio(self, request, data, kind == "open")
    return
  }
  if format == "idml" || (format == "" && @idml.detect(data)) {
    native_convert_idml(self, request, data, kind == "open")
    return
  }
  if format == "pdf" || (format == "" && @pdf.detect(data)) {
    native_convert_pdf(self, request, data, kind == "open")
    return
  }
  if format == "docx" || (format == "" && @docx.detect(data)) {
    native_convert_docx(self, request, data, kind == "open", detected=format == "")
    return
  }
  if format == "pptx" || (format == "" && @pptx.detect(data)) {
    native_convert_pptx(self, request, data, kind == "open", database)
    return
  }
  if format == "xlsx" || (format == "" && @xlsx.detect_xlsx(head, data)) {
    native_convert_xlsx(self, request, data, kind == "open", database, font_selected)
    return
  }
  if format == "csv" {
    native_convert_csv(request, data, name, kind == "open", database)
    return
  }
  if format == "markdown" {
    native_convert_markdown(self, request, data, kind == "open")
    return
  }
  if format == "html" {
    native_convert_html(self, request, data, kind == "open")
    return
  }
  if format == "audio" {
    native_convert_audio(request, data, kind == "open")
    return
  }
  if format == "font" || (format == "" && @font.detect(data)) {
    native_convert_font(request, data, kind == "open", database)
    return
  }
  if format == "tiff" || (format == "" && @tiff.detect(data)) {
    native_convert_tiff(self, request, data, kind == "open")
    return
  }
  if format == "psd" || (format == "" && @psd.detect(data)) {
    native_convert_psd(self, request, data, kind == "open")
    return
  }
  if format == "emf" || (format == "" && @emf.detect(data)) {
    native_convert_emf(request, data, kind == "open")
    return
  }
  if format == "xdw" || (format == "" && @xdw.xdw_detect(data)) {
    native_convert_xdw(self, request, data, kind == "open")
    return
  }
  if format == "hpgl" || (format == "" && @hpgl.detect(head)) {
    native_convert_hpgl(self, request, data, kind == "open", database)
    return
  }
  if format == "jww" || (format == "" && @jww.detect(data)) {
    native_convert_jww(request, data, kind == "open", database)
    return
  }
  if format == "dxf" || (format == "" && @dxf.detect(data)) {
    native_convert_dxf(request, data, kind == "open", database)
    return
  }
  if format == "sxf" || (format == "" && @sxf.detect(data)) {
    native_convert_sxf(request, data, kind == "open", database)
    return
  }
  if format == "cgm" || (format == "" && @cgm.detect(data)) {
    native_convert_cgm(request, data, kind == "open", database)
    return
  }
  if format == "drawio" || (format == "" && @drawio.detect(data)) {
    native_convert_drawio(request, data, kind == "open", database)
    return
  }
  if format == "parquet" || (format == "" && @parquet.detect(data)) {
    native_convert_parquet(request, data, kind == "open", database)
    return
  }
  let result = @image.convert(data, name~) catch {
    @image.ImageFailure(message) => {
      if format == "" &&
        message ==
        "image: input is not a supported BMP, ICO, JPEG, PNG, GIF, WebP, AVIF or SVG image" {
        let lower = name.to_lower()
        let font_named = lower.has_suffix(".ttf") ||
          lower.has_suffix(".otf") ||
          lower.has_suffix(".ttc") ||
          lower.has_suffix(".otc") ||
          lower.has_suffix(".woff") ||
          lower.has_suffix(".woff2")
        let csv_named = lower.has_suffix(".csv") ||
          lower.has_suffix(".tsv") ||
          lower.has_suffix(".tab")
        let head = data[:if data.length() < 1024 {
          data.length()
        } else {
          1024
        }].to_owned()
        let strong_other = @hpgl.detect(head) ||
          @utf8.decode_lossy(head).contains("%PDF-")
        let office_named = native_named_office_format(lower)
        if office_named == "xlsx" && !strong_other {
          native_convert_xlsx(self, request, data, kind == "open", database, font_selected)
          return
        }
        if office_named == "docx" && !strong_other {
          native_convert_docx(self, request, data, kind == "open")
          return
        }
        if office_named == "pptx" && !strong_other {
          native_convert_pptx(self, request, data, kind == "open", database)
          return
        }
        if font_named && !strong_other {
          native_convert_font(request, data, kind == "open", database)
          return
        }
        if (lower.has_suffix(".mp3") || lower.has_suffix(".m4a") ||
          lower.has_suffix(".m4b") || lower.has_suffix(".m4p") ||
          lower.has_suffix(".aac") || lower.has_suffix(".flac") ||
          lower.has_suffix(".ogg") || lower.has_suffix(".oga") ||
          lower.has_suffix(".opus") || lower.has_suffix(".spx") ||
          lower.has_suffix(".wav") || lower.has_suffix(".wave") ||
          lower.has_suffix(".aif") || lower.has_suffix(".aiff") ||
          lower.has_suffix(".aifc")) && !strong_other {
          native_convert_audio(request, data, kind == "open")
          return
        }
        if (lower.has_suffix(".html") || lower.has_suffix(".htm") ||
          lower.has_suffix(".xhtml")) && !strong_other {
          native_convert_html(self, request, data, kind == "open")
          return
        }
        if (lower.has_suffix(".md") || lower.has_suffix(".markdown") ||
          lower.has_suffix(".mdown") || lower.has_suffix(".mkd") ||
          lower.has_suffix(".mdx")) && !strong_other {
          native_convert_markdown(self, request, data, kind == "open")
          return
        }
        if (lower.has_suffix(".vsdx") || lower.has_suffix(".vsdm") ||
          lower.has_suffix(".vstx") || lower.has_suffix(".vstm")) &&
          !strong_other {
          native_convert_visio(self, request, data, kind == "open")
          return
        }
        if lower.has_suffix(".idml") && !strong_other {
          native_convert_idml(self, request, data, kind == "open")
          return
        }
        let parquet_named = lower.has_suffix(".parquet") || lower.has_suffix(".parq") || lower.has_suffix(".pqt")
        if parquet_named && !strong_other {
          native_convert_parquet(request, data, kind == "open", database)
          return
        }
        let drawio_named = lower.has_suffix(".drawio") || lower.has_suffix(".dio") ||
          lower.has_suffix(".drawio.svg") || lower.has_suffix(".drawio.png")
        if drawio_named && !strong_other {
          native_convert_drawio(request, data, kind == "open", database)
          return
        }
        let cgm_named = lower.has_suffix(".cgm") || lower.has_suffix(".cgz")
        if cgm_named && !strong_other {
          native_convert_cgm(request, data, kind == "open", database)
          return
        }
        let sxf_named = lower.has_suffix(".sfc") ||
          lower.has_suffix(".p21") ||
          lower.has_suffix(".p2z")
        if sxf_named && !strong_other {
          native_convert_sxf(request, data, kind == "open", database)
          return
        }
        let dxf_named = lower.has_suffix(".dxf")
        if dxf_named && !strong_other {
          native_convert_dxf(request, data, kind == "open", database)
          return
        }
        let jww_named = lower.has_suffix(".jww")
        if jww_named && !strong_other {
          native_convert_jww(request, data, kind == "open", database)
          return
        }
        let hpgl_named = lower.has_suffix(".plt") ||
          lower.has_suffix(".hpgl") ||
          lower.has_suffix(".hgl") ||
          lower.has_suffix(".hpg") ||
          lower.has_suffix(".hp2") ||
          lower.has_suffix(".rtl")
        if hpgl_named && !strong_other {
          native_convert_hpgl(self, request, data, kind == "open", database)
          return
        }
        let ai_named = lower.has_suffix(".ai")
        let tiff_named = lower.has_suffix(".tif") || lower.has_suffix(".tiff")
        let psd_named = lower.has_suffix(".psd") || lower.has_suffix(".psb")
        let emf_named = lower.has_suffix(".emf") || lower.has_suffix(".wmf")
        if ai_named && !strong_other {
          native_convert_ai(self, request, data, kind == "open")
          return
        }
        if tiff_named && !strong_other {
          native_convert_tiff(self, request, data, kind == "open")
          return
        }
        if psd_named && !strong_other {
          native_convert_psd(self, request, data, kind == "open")
          return
        }
        if emf_named && !strong_other {
          native_convert_emf(request, data, kind == "open")
          return
        }
        let csv_detected = if csv_named ||
          native_known_named_format(name) ||
          strong_other {
          false
        } else {
          @csv.detect(data) catch {
            _ => false
          }
        }
        if !strong_other && (csv_named || csv_detected) {
          native_convert_csv(request, data, name, kind == "open", database)
          return
        }
      }
      let code = if format == "" &&
        message ==
        "image: input is not a supported BMP, ICO, JPEG, PNG, GIF, WebP, AVIF or SVG image" {
        "unknown-format"
      } else {
        ""
      }
      native_converter_error(request, message, code)
      return
    }
    error => {
      native_converter_error(request, error.to_string(), "")
      return
    }
  }
  native_converter_result(
    request,
    result.bdf,
    result.format,
    result.summary,
    result.warnings,
    kind == "open",
  )
}

///|
fn native_convert_csv(
  request : ConverterRequest,
  data : Bytes,
  file_name : String,
  opened : Bool,
  database : @fontdb.Database?,
) -> Unit {
  let params : Map[String, String] = Map([])
  for key in ["charset", "delimiter", "quote", "header", "data", "table"] {
    params[key] = native_converter_param(request, key)
  }
  let options = @csv.parse_params(params) catch {
    @csv.InvalidDialect(message) => {
      native_converter_error(request, message, "")
      return
    }
    error => {
      native_converter_error(request, error.to_string(), "")
      return
    }
  }
  let name = if file_name == "" { "" } else { @csv.sheet_name(file_name) }
  let convert = () => {
    match database {
      Some(db) =>
        @csv.convert_with_fonts(
          data,
          db,
          name~,
          charset=options.charset,
          delimiter=options.delimiter,
          quote=options.quote,
          header=options.header,
          data_mode=options.data_mode,
          table_style=options.table_style,
          no_woff2=true,
        )
      None =>
        @csv.convert_no_fonts(
          data,
          name~,
          charset=options.charset,
          delimiter=options.delimiter,
          quote=options.quote,
          header=options.header,
          data_mode=options.data_mode,
          table_style=options.table_style,
        )
    }
  }
  let result = convert() catch {
    @csv.InvalidDialect(message) => {
      native_converter_error(request, message, "")
      return
    }
    error => {
      native_converter_error(request, error.to_string(), "")
      return
    }
  }
  native_converter_result(
    request,
    result.bdf,
    "csv",
    @csv.summary(result.parsed),
    result.warnings,
    opened,
  )
}

///|
fn native_stream_multipage(
  state : NativeConverterState,
  request : ConverterRequest,
  bdf : Bytes,
  format : String,
  summary : String,
  warnings : Array[String],
  pages : Int32,
  opened : Bool,
) -> Unit {
  if opened && pages > 0 {
    let id = state.next_stream
    state.next_stream += 1
    state.streams[id] = { bdf, pages, format, summary, warnings, }
    native_converter_stream_open(request, bdf, format, summary, warnings, pages, id)
  } else {
    native_converter_result(request, bdf, format, summary, warnings, opened)
  }
}

///|
fn native_convert_ai(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
) -> Unit {
  let result = @ai.convert(
    data,
    box=native_converter_param(request, "box"),
    title=native_converter_param(request, "title"),
    no_text_index=native_converter_param(request, "no_text_index") == "true",
    no_share_prefix=native_converter_param(request, "no_share_prefix") == "true",
  ) catch {
    @ai.AiInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  let (bdf, pages) = native_select_pages(request, result.bdf, result.pages)
  native_stream_multipage(
    state, request, bdf, "ai", result.summary, result.warnings, pages, opened,
  )
}

///|
fn native_tiff_message(message : String) -> String {
  if message.has_prefix("TIFF: ") {
    "tiff: " + message[6:].to_string()
  } else if message.has_prefix("tiff: ") {
    message
  } else {
    "tiff: " + message
  }
}

///|
fn native_convert_html(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
) -> Unit {
  let result = @html.convert(
    data,
    title=native_converter_param(request, "title"),
  ) catch {
    @html.HtmlInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  let (bdf, pages) = native_select_pages(request, result.bdf, result.pages)
  native_stream_multipage(
    state, request, bdf, "html", result.summary, result.warnings, pages,
    opened,
  )
}

///|
fn native_convert_audio(
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
) -> Unit {
  let play_text = native_converter_param(request, "play")
  let play = if play_text == "" {
    true
  } else {
    match play_text.to_lower() {
      "true" | "1" | "yes" | "on" => true
      "false" | "0" | "no" | "off" => false
      _ => {
        native_converter_error(
          request,
          "audio: parameter play: \"" + play_text + "\" is not a boolean",
          "",
        )
        return
      }
    }
  }
  let result = @audio.convert(
    data,
    title=native_converter_param(request, "title"),
    file_name=native_converter_param(request, "name"),
    play~,
  ) catch {
    @audio.AudioInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  native_converter_result(
    request, result.bdf, "audio", result.summary, result.warnings, opened,
  )
}

///|
fn native_convert_markdown(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
) -> Unit {
  let result = @markdown.convert(
    data,
    title=native_converter_param(request, "title"),
    views=native_converter_param(request, "views"),
    size=@string.parse_double(native_converter_param(request, "size")) catch {
      _ => 0.0
    },
    width=@string.parse_double(native_converter_param(request, "width")) catch {
      _ => 0.0
    },
    font=native_converter_param(request, "font"),
    mono=native_converter_param(request, "mono"),
  ) catch {
    @markdown.MarkdownInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  let (bdf, pages) = native_select_pages(request, result.bdf, result.pages)
  native_stream_multipage(
    state, request, bdf, "markdown", result.summary, result.warnings,
    pages, opened,
  )
}

///|
fn native_convert_visio(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
) -> Unit {
  let result = @visio.convert(
    data,
    title=native_converter_param(request, "title"),
  ) catch {
    @visio.VisioInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  let (bdf, pages) = native_select_pages(request, result.bdf, result.pages)
  native_stream_multipage(
    state, request, bdf, "visio", result.summary, result.warnings, pages,
    opened,
  )
}

///|
fn native_convert_idml(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
) -> Unit {
  let result = @idml.convert(
    data,
    title=native_converter_param(request, "title"),
  ) catch {
    @idml.IdmlInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  let (bdf, pages) = native_select_pages(request, result.bdf, result.pages)
  native_stream_multipage(
    state, request, bdf, "idml", result.summary, result.warnings, pages,
    opened,
  )
}

///|
fn native_convert_tiff(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
) -> Unit {
  let dpi_text = native_converter_param(request, "dpi")
  let dpi = if dpi_text == "" {
    0.0
  } else {
    @string.parse_double(dpi_text) catch {
      _ => {
        native_converter_error(
          request,
          "parameter dpi: \"" + dpi_text + "\" is not a positive number",
          "",
        )
        return
      }
    }
  }
  if dpi_text != "" && !(dpi > 0.0) {
    native_converter_error(
      request,
      "parameter dpi: \"" + dpi_text + "\" is not a positive number",
      "",
    )
    return
  }
  let result = @tiff.convert(
    data,
    title=native_converter_param(request, "title"),
    dpi~,
  ) catch {
    @tiff.TiffInvalid(message) => {
      native_converter_error(request, native_tiff_message(message), "")
      return
    }
  }
  let (bdf, pages) = native_select_pages(request, result.bdf, result.pages)
  native_stream_multipage(
    state, request, bdf, "tiff", result.summary, result.warnings, pages,
    opened,
  )
}

///|
fn native_convert_psd(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
) -> Unit {
  let artboards_text = native_converter_param(request, "artboards")
  let artboards = if artboards_text == "" {
    true
  } else {
    match artboards_text.to_lower() {
      "true" | "1" | "yes" | "on" => true
      "false" | "0" | "no" | "off" => false
      _ => {
        native_converter_error(
          request,
          "parameter artboards: \"" + artboards_text + "\" is not a boolean",
          "",
        )
        return
      }
    }
  }
  let result = @psd.convert(
    data,
    title=native_converter_param(request, "title"),
    artboards~,
  ) catch {
    @psd.PsdInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  let (bdf, pages) = native_select_pages(request, result.bdf, result.pages)
  native_stream_multipage(
    state, request, bdf, "psd", result.summary, result.warnings, pages,
    opened,
  )
}

///|
fn native_convert_emf(
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
) -> Unit {
  let result = @emf.convert(
    data,
    title=native_converter_param(request, "title"),
  ) catch {
    @emf.EmfInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  native_converter_result(
    request, result.bdf, "emf", result.summary, result.warnings, opened,
  )
}

///|
/// The DocuWorks options a request asks for.
///
/// `native_converter_param` turns a missing value into "", which
/// `parse_params` reads as the default, so a request that does not mention
/// `include_hidden` keeps covered text out of the index.
fn native_xdw_options(request : ConverterRequest) -> @xdw.Params raise @xdw.XdwError {
  let params : Map[String, String] = Map([])
  params["include_hidden"] = native_converter_param(request, "include_hidden")
  @xdw.parse_params(params)
}

///|
extern "js" fn native_xdw_full_view(request : ConverterRequest) -> Bool =
  #|({options={}}) => {
  #| const {pages,view,views,params}=options;
  #| return (pages==null || pages==='') &&
  #|   [view,views,params?.view,params?.views].every(v=>v==null || v==='' || v==='pages');
  #|}

///|
fn native_convert_xdw(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
) -> Unit {
  let options = native_xdw_options(request) catch {
    @xdw.XdwInvalidParam(message) => {
      native_converter_error(request, message, "")
      return
    }
    error => {
      native_converter_error(request, error.to_string(), "")
      return
    }
  }
  if opened && native_progressive_preview(request) && native_xdw_full_view(request) {
    let session = @xdw.xdw_open_preview(data, include_hidden=options.include_hidden) catch {
      error => { native_converter_error(request, error.to_string(), ""); return }
    }
    if session is Some(session) {
      let outline = session.outline() catch {
        error => { native_converter_error(request, error.to_string(), ""); return }
      }
      let id = state.next_stream
      state.next_stream += 1
      state.xdw_streams[id] = session
      native_converter_stream_open(request, outline, "xdw", "", [], session.pages(), id, provisional=true)
      return
    }
  }
  let result = @xdw.xdw_convert(data, include_hidden=options.include_hidden) catch {
    e => {
      native_converter_error(request, e.to_string(), "")
      return
    }
  }
  native_converter_result(
    request, result.bdf, "xdw", result.summary, result.warnings, opened,
  )
}

///|
/// The number of pages a selection keeps from an input of `count` pages.
///
/// `select_pages` keeps the pages that exist, in document order, so a closed
/// range that runs past the input contributes only its in-range pages.
fn native_selected_page_count(numbers : Array[Int64], count : Int32) -> Int32 {
  let seen : Map[Int64, Bool] = Map([])
  let mut kept = 0
  for number in numbers {
    if number >= 1L && number <= count.to_int64() && !seen.contains(number) {
      seen[number] = true
      kept += 1
    }
  }
  kept
}

///|
/// The document a request selects, and the number of pages it holds.
///
/// The count describes the returned document, not the input: `open` reports it
/// as `pages`, and a stream indexes the selected pages from zero.
fn native_select_pages(
  request : ConverterRequest,
  bdf : Bytes,
  count : Int32,
) -> (Bytes, Int32) {
  native_select_pages_spec(native_converter_option(request, "pages"), bdf, count)
}

///|
fn native_select_pages_spec(spec : String, bdf : Bytes, count : Int) -> (Bytes, Int) {
  if spec == "" || count <= 0 {
    return (bdf, count)
  }
  let spans = @convert.parse_pages(spec) catch { _ => return (bdf, count) }
  let numbers = @convert.page_numbers(spans, count.to_int64()) catch {
    _ => return (bdf, count)
  }
  match numbers {
    Some(values) if !values.is_empty() => {
      let selected = @core.select_pages(bdf, values) catch {
        _ => return (bdf, count)
      }
      (selected, native_selected_page_count(values, count))
    }
    _ => (bdf, count)
  }
}

///|
fn native_convert_hpgl(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
  database : @fontdb.Database?,
) -> Unit {
  let result = @hpgl.convert(
    data,
    title=native_converter_param(request, "title"),
    colors=native_converter_param(request, "colors"),
    no_text_index=native_converter_param(request, "no_text_index") == "true",
    db=database,
  ) catch {
    @hpgl.HpglInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  let (bdf, pages) = native_select_pages(request, result.bdf, result.pages)
  native_stream_multipage(
    state, request, bdf, "hpgl", result.summary, result.warnings, pages, opened,
  )
}

///|
fn native_convert_jww(
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
  database : @fontdb.Database?,
) -> Unit {
  let result = @jww.convert(
    data,
    title=native_converter_param(request, "title"),
    colors=native_converter_param(request, "colors"),
    no_text_index=native_converter_param(request, "no_text_index") == "true",
    db=database,
  ) catch {
    @jww.JwwInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  native_converter_result(request, result.bdf, "jww", result.summary, result.warnings, opened)
}

///|
fn native_convert_dxf(
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
  database : @fontdb.Database?,
) -> Unit {
  let result = @dxf.convert(
    data,
    title=native_converter_param(request, "title"),
    views=native_converter_param(request, "views"),
    light=native_converter_param(request, "light") == "true",
    no_text_index=native_converter_param(request, "no_text_index") == "true",
    db=database,
  ) catch {
    @dxf.DxfInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  native_converter_result(request, result.bdf, "dxf", result.summary, result.warnings, opened)
}

///|
fn native_convert_sxf(
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
  database : @fontdb.Database?,
) -> Unit {
  let result = @sxf.convert(
    data,
    title=native_converter_param(request, "title"),
    light=native_converter_param(request, "light") == "true",
    no_text_index=native_converter_param(request, "no_text_index") == "true",
    db=database,
  ) catch {
    @sxf.SxfInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  native_converter_result(request, result.bdf, "sxf", result.summary, result.warnings, opened)
}

///|
fn native_convert_cgm(
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
  database : @fontdb.Database?,
) -> Unit {
  let result = @cgm.convert(
    data,
    title=native_converter_param(request, "title"),
    no_text_index=native_converter_param(request, "no_text_index") == "true",
    db=database,
  ) catch {
    @cgm.CgmInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  native_converter_result(request, result.bdf, "cgm", result.summary, result.warnings, opened)
}

///|
fn native_convert_drawio(
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
  database : @fontdb.Database?,
) -> Unit {
  let result = @drawio.convert(
    data,
    title=native_converter_param(request, "title"),
    db=database,
  ) catch {
    @drawio.DrawioInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  native_converter_result(request, result.bdf, "drawio", result.summary, result.warnings, opened)
}

///|
fn native_convert_parquet(
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
  database : @fontdb.Database?,
) -> Unit {
  let _ = database
  let result = @parquet.convert(
    data,
    title=native_converter_param(request, "title"),
    no_text_index=native_converter_param(request, "no_text_index") == "true",
  ) catch {
    @parquet.ParquetInputInvalid(message) => {
      native_converter_error(request, message, "")
      return
    }
  }
  native_converter_result(request, result.bdf, "parquet", result.summary, result.warnings, opened)
}

///|
fn native_convert_pdf(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
) -> Unit {
  let password = match native_converter_param(request, "password") {
    "" => native_converter_option(request, "password")
    value => value
  }
  if opened && native_progressive_preview(request) {
    try {
      let session = @pdf.open_session(
        data, box=native_converter_param(request, "box"), kind=native_converter_param(request, "kind"),
        title=native_converter_param(request, "title"), no_text_index=native_converter_param(request, "no_text_index") == "true",
        no_share_prefix=native_converter_param(request, "no_share_prefix") == "true", password~,
      )
      let count = session.pages()
      let (outline, kept) = native_select_pages(request, session.outline(), count)
      if kept == 0 {
        let whole = session.finish()
        let (bdf, _) = native_select_pages(request, whole.bdf, count)
        native_converter_result(request, bdf, "pdf", whole.summary, whole.warnings, true)
        return
      }
      let mut indices = Array::makei(count, i => i)
      if kept < count {
        let spans = @convert.parse_pages(native_converter_option(request, "pages"))
        if @convert.page_numbers(spans, count.to_int64()) is Some(numbers) {
          let selected : Map[Int64, Bool] = {}
          for n in numbers { selected[n] = true }
          indices = indices.filter(i => selected.contains(i.to_int64() + 1L))
        }
      }
      let id = state.next_stream
      state.next_stream += 1
      state.pdf_streams[id] = { session, indices, selection: native_converter_option(request, "pages") }
      native_converter_stream_open(request, outline, "pdf", "", [], kept, id, provisional=true)
    } catch {
      @pdf.PdfFailure(message) => native_converter_error(request, "pdf: " + message, "")
      error => native_converter_error(request, error.to_string(), "")
    }
    return
  }
  let result = @pdf.convert(
    data,
    box=native_converter_param(request, "box"),
    kind=native_converter_param(request, "kind"),
    title=native_converter_param(request, "title"),
    no_text_index=native_converter_param(request, "no_text_index") == "true",
    no_share_prefix=native_converter_param(request, "no_share_prefix") == "true",
    password~,
  ) catch {
    @pdf.PdfFailure(message) => {
      native_converter_error(request, "pdf: " + message, "")
      return
    }
  }
  let (bdf, pages) = native_select_pages(request, result.bdf, result.pages)
  if opened && pages > 0 {
    let id = state.next_stream
    state.next_stream += 1
    state.streams[id] = {
      bdf,
      pages,
      format: "pdf",
      summary: result.summary,
      warnings: result.warnings,
    }
    native_converter_stream_open(
      request,
      bdf,
      "pdf",
      result.summary,
      result.warnings,
      pages,
      id,
    )
  } else {
    native_converter_result(
      request,
      bdf,
      "pdf",
      result.summary,
      result.warnings,
      opened,
    )
  }
}

///|
extern "js" fn native_reply_detect_docx(request : ConverterRequest, detected : Bool) -> Unit =
  #|(r,value) => self.postMessage({id:r.id,ok:true,result:value})

///|
extern "js" fn native_word_preview_view(request : ConverterRequest) -> String =
  #|({options:o={}}) => !o.params?.views && !o.views && !o.format ? o.docxPreview?.view??'' : ''

///|
extern "js" fn native_accepts_docx_preview(request : ConverterRequest, kind : String) -> Bool =
  #|({options:o={}},kind) => o.progressivePreview===true &&
  #| Array.isArray(o.acceptedPreviewKinds) && o.acceptedPreviewKinds.every(k=>typeof k==='string') &&
  #| o.acceptedPreviewKinds.includes(kind) && !o.fontFiles?.length && !o.fonts?.length

///|
fn native_convert_docx(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
  detected~ : Bool = false,
) -> Unit {
  let pages_option = native_converter_option(request, "pages")
  let view = if detected { native_word_preview_view(request) } else { "" }
  let page_view = view == "pages"
  let both = view == "both"
  if opened && (page_view || both) &&
    native_accepts_docx_preview(request, if both { "docxBoth" } else { "docxPages" }) {
    let title = native_converter_param(request, "title")
    let preview = (if both && pages_option == "" {
      @docx.open_docx_default_both_preview(data, title~)
    } else {
      @docx.open_docx_preview(data, title~, pages=pages_option)
    }) catch { _ => None }
    if preview is Some(session) {
      let outline = session.outline() catch { e => { native_converter_error(request, e.to_string(), ""); return } }
      let id = state.next_stream
      state.next_stream += 1
      state.docx_streams[id] = (session, both)
      native_converter_stream_open(request, outline, "docx", "", [], session.pages(), id, provisional=true)
      return
    }
  }
  let result = @docx.convert(
    data,
    title=native_converter_param(request, "title"),
    views=if page_view { "pages" } else { native_converter_param(request, "views") },
    pages=pages_option,
  ) catch {
    @docx.DocxInvalid(message) => {
      native_converter_error(request, "docx: " + message, "")
      return
    }
    _ => {
      native_converter_error(request, "docx: conversion failed", "")
      return
    }
  }
  let (bdf, pages) = if pages_option == "" {
    native_select_pages(request, result.bdf, result.pages)
  } else {
    (result.bdf, result.pages)
  }
  if opened && pages > 0 {
    let id = state.next_stream
    state.next_stream += 1
    state.streams[id] = {
      bdf,
      pages,
      format: "docx",
      summary: result.summary,
      warnings: result.warnings,
    }
    native_converter_stream_open(
      request,
      bdf,
      "docx",
      result.summary,
      result.warnings,
      pages,
      id,
    )
  } else {
    native_converter_result(
      request,
      bdf,
      "docx",
      result.summary,
      result.warnings,
      opened,
    )
  }
}

///|
fn native_pptx_error(request : ConverterRequest, error : Error) -> Unit {
  let message = match error {
    @pptx.PptxInvalid(message) => message
    _ => "conversion failed"
  }
  native_converter_error(request, "pptx: " + message, "")
}

///|
fn native_convert_pptx(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
  database : @fontdb.Database?,
) -> Unit {
  let pages_option = native_converter_option(request, "pages")
  let session = @pptx.open_session(
    data,
    title=native_converter_param(request, "title"),
    pages=pages_option,
    db=database,
  ) catch {
    error => {
      native_pptx_error(request, error)
      return
    }
  }
  let progressive = opened && native_progressive_preview(request)
  if progressive && session.pages() > 0 {
    let outline = session.outline() catch {
      error => {
        native_pptx_error(request, error)
        return
      }
    }
    let id = state.next_stream
    state.next_stream += 1
    state.pptx_streams[id] = session
    native_converter_stream_open(
      request, outline, "pptx", "", [], session.pages(), id, provisional=true,
    )
    return
  }
  let result = session.finish() catch {
    error => {
      native_pptx_error(request, error)
      return
    }
  }
  if progressive {
    native_converter_result(
      request, result.bdf, "pptx", result.summary, result.warnings, true,
    )
    return
  }
  let (bdf, pages) = if pages_option == "" {
    native_select_pages(request, result.bdf, result.pages)
  } else {
    (result.bdf, result.pages)
  }
  if opened && pages > 0 {
    let id = state.next_stream
    state.next_stream += 1
    state.streams[id] = {
      bdf,
      pages,
      format: "pptx",
      summary: result.summary,
      warnings: result.warnings,
    }
    native_converter_stream_open(
      request,
      bdf,
      "pptx",
      result.summary,
      result.warnings,
      pages,
      id,
    )
  } else {
    native_converter_result(
      request,
      bdf,
      "pptx",
      result.summary,
      result.warnings,
      opened,
    )
  }
}

///|
extern "js" fn native_accepts_sheet_views(request : ConverterRequest) -> Bool =
  #|r => r.options?.progressivePreview === true && Array.isArray(r.options.acceptedPreviewKinds) && r.options.acceptedPreviewKinds.every(k=>typeof k === 'string') && r.options.acceptedPreviewKinds.includes('sheetViews')

///|
fn native_xlsx_error(request : ConverterRequest, error : Error) -> Unit {
  match error {
    @xlsx.InvalidXlsxInput(message) => native_converter_error(request,message,"")
    _ => native_converter_error(request,error.to_string(),"")
  }
}

///|
fn native_convert_xlsx(
  state : NativeConverterState,
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
  database : @fontdb.Database?,
  selected : Bool,
) -> Unit {
  let file_name = native_converter_option(request, "name")
  let views = native_converter_param(request, "views")
  let paper = native_converter_param(request, "paper")
  let pages = native_converter_option(request, "pages")
  let hidden = native_converter_param(request, "hidden")
  let include_hidden = match hidden {
    "1" | "t" | "T" | "true" | "TRUE" | "True" => true
    "" | "0" | "f" | "F" | "false" | "FALSE" | "False" => false
    _ => {
      native_converter_error(request, "xlsx: invalid hidden boolean: " + hidden, "")
      return
    }
  }
  let font_data = match database {
    Some(db) if db.faces().length() > 0 => {
      let font = db.face(0).unwrap().font
      // A selected face from a collection must be embedded as a standalone
      // SFNT. Never hand the whole collection to XLSX, which would embed the
      // unselected faces too.
      if selected && font.data().has_prefix(b"ttcf") {
        Some(font.standalone_program() catch {
          _ => {
            native_converter_error(
              request,
              "xlsx: selected collection face cannot be embedded as a standalone font",
              "",
            )
            return
          }
        })
      } else {
        Some(font.data())
      }
    }
    _ => None
  }
  if opened && native_accepts_sheet_views(request) && (views == "" || views == "sheet") &&
    pages == "" && native_converter_option(request,"view") == "" {
    let preview = @xlsx.open_sheet_preview(data,include_hidden~,font_data~,paper~) catch {
      error => { native_xlsx_error(request,error); return }
    }
    if preview is Some(session) {
      let outline = session.outline() catch { error => { native_xlsx_error(request,error); return } }
      let id = state.next_stream
      state.next_stream += 1
      state.sheet_streams[id] = (session, font_data is Some(_))
      native_converter_stream_open(request,outline,"xlsx","",[],session.pages(),id,provisional=true)
      return
    }
  }
  let result = try {
    match font_data {
      Some(font) => @xlsx.convert_plain_with_font(data, font, file_name~, views~, paper~, pages~, include_hidden~)
      None => @xlsx.convert_plain_no_fonts(data, file_name~, views~, paper~, pages~, include_hidden~)
    }
  } catch {
    @xlsx.InvalidXlsxInput(message) => {
      native_converter_error(request, message, "")
      return
    }
    error => {
      native_converter_error(request, error.to_string(), "")
      return
    }
  }
  native_xlsx_result(request, result, font_data is Some(_), opened)
}

///|
fn native_xlsx_result(request : ConverterRequest, result : @xlsx.XlsxPlainResult, has_font : Bool, opened : Bool) -> Unit {
  let warnings : Array[String] = []
  if !has_font {
    warnings.push(
      "no fonts found; text is laid out with estimated metrics and not embedded",
    )
  }
  for warning in result.warnings {
    warnings.push(warning)
  }
  native_converter_result(
    request,
    result.bdf,
    "xlsx",
    "\{result.sheets} sheet(s), " +
    (if !has_font { "0" } else { "1" }) +
    " embedded font(s)",
    warnings,
    opened,
  )
}

///|
fn native_convert_font(
  request : ConverterRequest,
  data : Bytes,
  opened : Bool,
  database : @fontdb.Database?,
) -> Unit {
  let example_limit = @font.parse_example_limit(
    native_converter_param(request, "examples"),
  ) catch {
    @font.InvalidFontInput(message) => {
      native_converter_error(request, message, "")
      return
    }
    error => {
      native_converter_error(request, error.to_string(), "")
      return
    }
  }
  let options = @font.SpecimenOptions::new()
  let options : @font.SpecimenOptions = {
    selection: native_converter_param(request, "font"),
    title: options.title,
    text: native_converter_param(request, "text"),
    examples: example_limit,
    system_fonts: options.system_fonts,
    no_subset: options.no_subset,
    ignore_restrictions: options.ignore_restrictions,
    no_text_index: options.no_text_index,
    no_woff2: true,
  }
  let db = database.unwrap_or(@fontdb.Database::new())
  let result = @font.convert(data, db, options~) catch {
    @font.InvalidFontInput(message) => {
      native_converter_error(request, message, "")
      return
    }
    error => {
      native_converter_error(request, error.to_string(), "")
      return
    }
  }
  native_converter_result(
    request,
    result.bdf,
    "font",
    result.summary,
    result.warnings,
    opened,
  )
}

///|
extern "js" fn install_native_converter_listener(
  dispatch : (ConverterRequest) -> @js_async.Promise[Unit],
) -> Unit =
  #|(dispatch) => {self.onmessage=event=>{const request=event.data;Promise.resolve().then(()=>dispatch(request)).catch(e=>{const id=request?.type==='init'?0:Number(request?.id);self.postMessage({id,ok:false,error:e?.message??String(e),code:e?.code})})}}

///|
/// Install the MoonBit converter Worker for the native image, CSV and font formats.
#export_name("bdf_install_native_converter_worker")
pub fn bdf_install_native_converter_worker() -> Unit {
  let state : NativeConverterState = {
    ready: false,
    pdf_streams: {},
    pptx_streams: {},
    sheet_streams: {},
    docx_streams: {},
    xdw_streams: {},
    streams: Map([]),
    next_stream: 0,
  }
  install_native_converter_listener(request => {
    @js_async.Promise::from_async(() => state.dispatch(request))
  })
}

///|
/// Create a Worker backed by the MoonBit converter, with no Go runtime.
#export_name("bdf_create_native_converter")
pub fn bdf_create_native_converter(worker_url : String) -> BrowserConverter {
  bdf_create_converter(worker_url, "")
}


///|
extern "js" fn native_progressive_preview(request : ConverterRequest) -> Bool =
  #|(request) => request.options?.progressivePreview === true && !request.options?.docxPreview?.only
