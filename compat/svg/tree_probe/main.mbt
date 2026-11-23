///|
fn main raise {
  let result : Map[String, Json] = Map([])
  for
    (name, source, depth, limit) in [
      ("empty", "<svg/>", 256, 100),
      (
        "basic", "<svg width=\"10\"><g><rect id=\"x\"/><circle id=\"x\"/></g></svg>",
        256, 100,
      ),
      (
        "namespaces", "<s:svg xmlns:s=\"urn:s\" xmlns:x=\"urn:x\" s:height=\"20\"><s:use x:href=\"#old\" href=\"#new\"/><s:use href=\"#new\" x:href=\"#old\"/></s:svg>",
        256, 100,
      ),
      (
        "text", "<svg><g>ignored<text>A&amp;B<![CDATA[<C>]]>D<tspan>two</tspan>end</text><a>link</a><title>ignored</title></g></svg>",
        256, 100,
      ),
      (
        "whitespace", "<svg>outside<text> a  b </text><textPath>x</textPath></svg>",
        256, 100,
      ),
      ("depth", "<svg><g><rect/></g><circle/></svg>", 2, 100),
      ("nodes", "<svg><g/><rect/><circle/></svg>", 256, 2),
      (
        "style", "<svg><style>rect { fill: red }</style><rect id=\"r\"/></svg>",
        256, 100,
      ),
      ("nonstandard-namespace", "<svg xmlns=\"urn:other\"><g/></svg>", 256, 100),
      (
        "empty-id", "<svg><g id=\"\"/><g id=\"a\"/><g id=\"a\"/></svg>", 256, 100,
      ),
      (
        "xml-decl-utf8", "<?xml version=\"1.0\" encoding=\"UTF-8\"?><svg><rect/></svg>",
        256, 100,
      ),
    ] {
    let tree = @svg.parse_tree(
      @utf8.encode(source),
      max_depth=depth,
      max_nodes=limit,
    )
    let nodes : Array[Json] = []
    for node in tree.nodes {
      let attrs : Map[String, Json] = Map([])
      for key, value in node.attributes {
        attrs[key] = Json::string(value)
      }
      let children : Array[Json] = []
      for child in node.children {
        children.push(Json::number(child.to_double()))
      }
      let parent = match node.parent {
        Some(i) => Json::number(i.to_double())
        None => Json::null()
      }
      let obj : Map[String, Json] = {
        "name": Json::string(node.name),
        "attrs": Json::object(attrs),
        "children": Json::array(children),
        "parent": parent,
        "text": Json::string(node.text),
      }
      nodes.push(Json::object(obj))
    }
    let ids : Map[String, Json] = Map([])
    for key, value in tree.ids {
      ids[key] = Json::number(value.to_double())
    }
    let obj : Map[String, Json] = {
      "nodes": Json::array(nodes),
      "ids": Json::object(ids),
      "warning_count": Json::number(tree.warnings.length().to_double()),
    }
    result[name] = Json::object(obj)
  }
  println(Json::object(result).stringify())
}
