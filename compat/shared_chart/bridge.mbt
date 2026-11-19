///|
#export_name("convert_pptx")
pub fn convert_pptx(bytes : Bytes) -> Bytes {
  (try! @pptx.convert(bytes)).bdf
}

///|
#export_name("convert_xlsx")
pub fn convert_xlsx(bytes : Bytes) -> Bytes {
  (try! @xlsx.convert_plain_no_fonts(bytes)).bdf
}

///|
#export_name("warnings_pptx")
pub fn warnings_pptx(bytes : Bytes) -> String {
  let warnings = (try! @pptx.convert(bytes)).warnings
  Json::array(warnings.map(Json::string)).stringify()
}

///|
#export_name("warnings_xlsx")
pub fn warnings_xlsx(bytes : Bytes) -> String {
  let warnings = (try! @xlsx.convert_plain_no_fonts(bytes)).warnings
  Json::array(warnings.map(Json::string)).stringify()
}
