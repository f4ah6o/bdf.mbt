///|
/// An interactive form field slot positioned on a BDF page (in pt from top-left).
#derive(Debug, Eq)
pub(all) struct FormSlot {
  id : String
  name : String
  path : Array[String]
  section : String
  row_index : Int
  kind : String
  view : String
  page : Int
  x : Double
  y : Double
  width : Double
  height : Double
  font_size : Double
  align : String
  options : Array[String]
  labels : Array[String]
  label : String
  read_only : Bool
  required : Bool
  max_len : Int
  option_value : String
}

///|
/// A repeating section / subtable anchor positioned on a BDF page.
#derive(Debug, Eq)
pub(all) struct SectionLayout {
  name : String
  mode : String
  row_count : Int
  max_rows : Int
  view : String
  page : Int
  x : Double
  y : Double
  width : Double
  height : Double
  columns : Array[String]
}

///|
pub fn FormSlot::new(
  id~ : String,
  name~ : String,
  path~ : Array[String],
  section? : String = "",
  row_index? : Int = -1,
  kind? : String = "text",
  view? : String = "pages",
  page? : Int = 0,
  x~ : Double,
  y~ : Double,
  width~ : Double,
  height~ : Double,
  font_size? : Double = 0.0,
  align? : String = "",
  options? : Array[String] = [],
  labels? : Array[String] = [],
  label? : String = "",
  read_only? : Bool = false,
  required? : Bool = false,
  max_len? : Int = 0,
  option_value? : String = "",
) -> FormSlot {
  {
    id,
    name,
    path,
    section,
    row_index,
    kind,
    view,
    page,
    x,
    y,
    width,
    height,
    font_size,
    align,
    options,
    labels,
    label,
    read_only,
    required,
    max_len,
    option_value,
  }
}

///|
pub fn FormSlot::to_json(self : FormSlot) -> Json {
  let out : Map[String, Json] = Map([])
  out["id"] = Json::string(self.id)
  out["name"] = Json::string(self.name)
  out["path"] = Json::array(self.path.map(Json::string))
  if self.section != "" {
    out["section"] = Json::string(self.section)
  }
  if self.row_index >= 0 {
    out["rowIndex"] = Json::number(self.row_index.to_double())
  }
  out["kind"] = Json::string(self.kind)
  out["view"] = Json::string(self.view)
  out["page"] = Json::number(self.page.to_double())
  out["x"] = Json::number(self.x)
  out["y"] = Json::number(self.y)
  out["width"] = Json::number(self.width)
  out["height"] = Json::number(self.height)
  if self.font_size > 0.0 {
    out["fontSize"] = Json::number(self.font_size)
  }
  if self.align != "" {
    out["align"] = Json::string(self.align)
  }
  if !self.options.is_empty() {
    out["options"] = Json::array(self.options.map(Json::string))
  }
  if !self.labels.is_empty() {
    out["labels"] = Json::array(self.labels.map(Json::string))
  }
  if self.label != "" {
    out["label"] = Json::string(self.label)
  }
  if self.read_only {
    out["readOnly"] = Json::boolean(true)
  }
  if self.required {
    out["required"] = Json::boolean(true)
  }
  if self.max_len > 0 {
    out["maxLength"] = Json::number(self.max_len.to_double())
  }
  if self.option_value != "" {
    out["optionValue"] = Json::string(self.option_value)
  }
  Json::object(out)
}

///|
pub fn SectionLayout::to_json(self : SectionLayout) -> Json {
  let out : Map[String, Json] = Map([])
  out["name"] = Json::string(self.name)
  if self.mode != "" {
    out["mode"] = Json::string(self.mode)
  }
  out["rowCount"] = Json::number(self.row_count.to_double())
  if self.max_rows > 0 {
    out["maxRows"] = Json::number(self.max_rows.to_double())
  }
  if self.view != "" {
    out["view"] = Json::string(self.view)
  }
  out["page"] = Json::number(self.page.to_double())
  out["x"] = Json::number(self.x)
  out["y"] = Json::number(self.y)
  out["width"] = Json::number(self.width)
  out["height"] = Json::number(self.height)
  out["columns"] = Json::array(self.columns.map(Json::string))
  Json::object(out)
}
