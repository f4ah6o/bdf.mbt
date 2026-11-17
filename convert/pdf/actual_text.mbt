///|
// Inline strings have already been unescaped by ContentLexer. Named-property
// strings are decoded by PdfFile exactly once. Preserve empty/non-string
// ActualText values as present replacements, matching the pinned interpreter.
fn PdfGraphics::property_actual_text(self : PdfGraphics, value : ContentValue) -> String? raise PdfStreamError {
  match value {
    Dictionary(entries) => {
      let mut result : String? = None
      for (key,value) in entries {
        if key == b"ActualText" {
          result = Some(match value {
            Literal(bytes) => pdf_decode_text(bytes)
            Hex(bytes) => pdf_decode_text(pdf_text_hex(bytes))
            _ => ""
          })
        }
      }
      result
    }
    Name(name) => match (self.file,self.resources) {
      (Some(file),Some(resources)) => {
        let props=file.page_deref(pdf_dict_get(resources,b"Properties"))
        let entry=file.page_deref(pdf_dict_get(props,name))
        match pdf_dict_get(entry,b"ActualText") {
          Some(value) => Some(file.metadata_text(Some(value)))
          None => None
        }
      }
      _ => None
    }
    _ => None
  }
}

///|
fn PdfGraphics::begin_marked_content(self : PdfGraphics, value : ContentValue?) -> Unit raise PdfStreamError {
  let hidden=match value {Some(v)=>!self.property_visible(v);None=>false}
  let replacement=match value {Some(v)=>self.property_actual_text(v);None=>None}
  if hidden || replacement is Some(_) { self.flush_text() }
  self.marked_content.push({outer:self.actual_text,hidden})
  if hidden {self.hidden+=1}
  if replacement is Some(text) {self.actual_text=Some({text,used:false})}
}

///|
fn PdfGraphics::actual_replacement(self : PdfGraphics, text : String) -> String {
  match self.actual_text {
    Some(actual) => {
      if actual.used {""} else {actual.used=true;actual.text}
    }
    None => text
  }
}
