///|
fn list_json(manifest : @core.Manifest) -> Json {
  Json::object({
    "schema": Json::string("bdf-ls/1"),
    "views": Json::array(
      manifest.views.map(view => {
        Json::object({
          "id": Json::string(view.id),
          "kind": Json::string(view.kind),
        })
      }),
    ),
    "parts": Json::array(
      manifest.parts.map(part => {
        Json::object({
          "hash": Json::string(part.hash),
          "kind": Json::string(part.kind),
        })
      }),
    ),
  })
}
