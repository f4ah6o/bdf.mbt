///|
test "markdown front matter preserves Dublin Core lists and quotes YAML scalars" {
  let meta = Json::object({
    "dc": Json::object({
      "title": Json::string("Title: example"),
      "creator": Json::array([Json::string("Alice"), Json::string("Bob")]),
      "publisher": Json::string("0123"),
      "subject": Json::string("true"),
      "description": Json::string("line\nnext"),
      "identifier": Json::string("-123"),
      "rights": Json::string(""),
    }),
  })
  assert_eq(
    front_matter(meta),
    "---\ntitle: \"Title: example\"\ncreator: [Alice, Bob]\npublisher: \"0123\"\nsubject: \"true\"\ndescription: \"line\\nnext\"\nidentifier: \"-123\"\nrights: \"\"\n---\n\n",
  )
}
