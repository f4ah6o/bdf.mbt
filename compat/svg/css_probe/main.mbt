///|
fn main raise {
  let cases = [
    ("unicode-lower", "<svg><style>.İ{FİLL:whİte;--Écart:wide;--𖺠cart:new}</style><rect id=\"r\" class=\"İ\"/><rect id=\"s\" class=\"i\"/><rect id=\"t\" style=\"FİLL:red;--Écart:inline;--𖺠cart:new-inline\"/></svg>", 4194304),
    ("unicode-space", "<svg><style> rect　{ fill: red!important }</style><rect id=\"r\" stroke=\" blue　\"/></svg>", 4194304),
    (
      "quoted-selector-comma", "<svg><style>rect[data=\",rect,\"]{fill:red}</style><rect id=\"r\"/></svg>",
      4194304,
    ),
    (
      "split-selector-cdata", "<svg><style>re<![CDATA[ct{fill:red}]]></style><rect id=\"r\"/></svg>",
      4194304,
    ),
    (
      "cascade", "<svg><style>rect{fill:blue}.a{fill:green}#x{fill:yellow}g .b{stroke:red}rect[width]{fill:pink}rect:hover{fill:pink}@media print{rect{fill:none}}circle{FILL:Red !important;stroke:url(#g)}</style><g><rect id=\"x\" class=\"a b\" fill=\"black\"/><rect id=\"y\" class=\"a\" style=\"fill:#fff;fill:black;stroke-width:2 !important\" stroke-width=\" 9 \"/></g><circle id=\"c\"/><rect id=\"p\" stroke=\" navy \"/></svg>",
      4194304,
    ),
    (
      "selector", "<svg><style>g &gt; rect{a:1} * {b:2} .k.l{c:3} rect.k, rect.k{d:4} #i.k{e:5}</style><g><g><rect id=\"i\" class=\"k l k\"/></g></g></svg>",
      4194304,
    ),
    (
      "comments", "<svg><style>/*a*/rect{fill:blue}/*x*/g{stroke:red}/*unclosed</style><g><rect/></g></svg>",
      4194304,
    ),
    (
      "combinators", "<svg><style>&gt; {fill:red} &gt; ,rect,&gt;&gt; {fill:blue} g &gt; rect{stroke:green}</style><g><rect id=\"r\"/></g></svg>",
      4194304,
    ),
    (
      "multiple-style", "<svg><style>rect{fill:red}</style><style><![CDATA[rect{fill:blue}]]></style><rect id=\"r\"/></svg>",
      4194304,
    ),
    (
      "small-budget", "<svg><style>*{fill:red}rect{stroke:blue}</style><rect id=\"r\"/></svg>",
      1,
    ),
    ("exact-budget", "<svg><style>svg{fill:red}</style></svg>", 1),
    (
      "partial-budget", "<svg><style>rect{a:one}#r{b:two}*{c:three} .x{d:four}</style><rect id=\"r\" class=\"x\"/></svg>",
      2,
    ),
    ("empty-rule", "<svg><style>rect{}</style><rect id=\"r\"/></svg>", 100),
    (
      "class-greater", "<svg><style>.foo{a:1} .bar{b:2} rect{c:3}</style><rect class=\"foo&gt;bar\"/></svg>",
      100,
    ),
  ]
  let out : Map[String, Json] = Map([])
  for (name, source, budget) in cases {
    let doc = @svg.parse_styled_tree(
      @utf8.encode(source),
      max_style_matches=budget,
    )
    let nodes : Array[Json] = []
    for index, node in doc.tree.nodes {
      let sheet = match doc.sheets[index] {
        Some(values) => {
          let obj : Map[String, Json] = Map([])
          for k, v in values {
            obj[k] = Json::string(v)
          }
          Json::object(obj)
        }
        None => Json::null()
      }
      let props : Map[String, Json] = Map([])
      for prop in ["fill", "stroke", "stroke-width", "--écart", "--𖺻cart", "a", "b", "c", "d", "e"] {
        match doc.declared(index, prop) {
          Some(v) => props[prop] = Json::string(v)
          None => ()
        }
      }
      let obj : Map[String, Json] = {
        "name": Json::string(node.name),
        "sheet": sheet,
        "declared": Json::object(props),
      }
      nodes.push(Json::object(obj))
    }
    out[name] = Json::object({
      "nodes": Json::array(nodes),
      "warning_count": Json::number(doc.tree.warnings.length().to_double()),
    })
  }
  println(Json::object(out).stringify())
}
