///|
#export_name("audit_markdown")
pub fn audit_markdown(bytes : Bytes, profile : String) -> String {
  let defaults = @md.MarkdownOptions::new()
  let options = {
    ..defaults,
    keep_running: profile == "keep-running",
    internal_links: profile == "internal-links",
    images: if profile == "images-none" {
      "none"
    } else {
      "zip"
    },
    tables: if profile == "tables-files" {
      "files"
    } else if profile == "tables-none" {
      "none"
    } else {
      "inline"
    },
  }
  let result = @md.write_bytes(bytes, options) catch {
    error => {
      let message = match error {
        @md.MarkdownError(message) => message
        _ => error.to_string()
      }
      return Json::object({
        "ok": Json::boolean(false),
        "error": Json::string(message),
      }).stringify()
    }
  }
  let files = result.files.map(f => {
    Json::object({
      "name": Json::string(f.name),
      "bytes": Json::string(@base64.encode(f.bytes)),
    })
  })
  Json::object({
    "ok": Json::boolean(true),
    "markdown": Json::string(result.markdown),
    "files": Json::array(files),
    "warnings": Json::array(result.warnings.map(w => Json::string(w))),
    "views": Json::number(result.views.to_double()),
    "images": Json::number(result.images.to_double()),
    "tables": Json::number(result.tables.to_double()),
  }).stringify()
}
