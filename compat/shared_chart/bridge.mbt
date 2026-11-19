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
