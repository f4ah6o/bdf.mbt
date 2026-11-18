// SVG CSS subset adapted from shibukawa/bdf image/svg/css.go at
// a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22 (MIT).
// See licenses/Shibukawa-bdf.txt.

///|
/// A bounded styled SVG tree. Sheet entries are indexed like tree.nodes;
/// None means no matching rule. No styles are inherited or rendered.
pub(all) struct SvgStyledTree {
  tree : SvgTree
  sheets : Array[Map[String, String]?]
}

///|
priv struct SvgCssCompound {
  tag : String
  id : String
  classes : Array[String]
}

///|
priv struct SvgCssRule {
  selector : Array[SvgCssCompound]
  specificity : Int32
  order : Int32
  declarations : Array[(String, String)]
}

///|
fn svg_css_words(source : String, combinators : Bool) -> Array[String] {
  let out : Array[String] = []
  let word = StringBuilder()
  for c in source {
    if svg_go_space(c.to_int()) || (combinators && c == '>') {
      let text = word.to_string()
      if text != "" {
        out.push(text)
        word.reset()
      }
    } else {
      word.write_char(c)
    }
  }
  let text = word.to_string()
  if text != "" {
    out.push(text)
  }
  out
}

///|
fn svg_css_selector(source : String) -> (Array[SvgCssCompound], Int32, Bool)? {
  let parts = svg_css_words(source, true)
  if parts.is_empty() {
    return None
  }
  if parts.length() > 32 {
    return Some(([], 0, true))
  }
  let compounds : Array[SvgCssCompound] = []
  let mut specificity = 0
  for part in parts {
    if part.length() > 1024 {
      return Some(([], 0, true))
    }
    let chars = part.to_array()
    let mut at = 0
    let mut tag = ""
    let mut id = ""
    let classes : Array[String] = []
    if chars[0] != '.' && chars[0] != '#' {
      while at < chars.length() &&
            chars[at] != '.' &&
            chars[at] != '#' &&
            chars[at] != '[' &&
            chars[at] != ':' {
        at += 1
      }
      tag = String::from_array(chars[:at])
      if tag == "*" {
        tag = ""
      } else {
        specificity += 1
      }
    }
    while at < chars.length() {
      let marker = chars[at]
      if marker != '.' && marker != '#' {
        return None
      }
      at += 1
      let start = at
      while at < chars.length() &&
            chars[at] != '.' &&
            chars[at] != '#' &&
            chars[at] != '[' &&
            chars[at] != ':' {
        at += 1
      }
      let text = String::from_array(chars[start:at])
      if marker == '.' {
        classes.push(text)
        if classes.length() > 32 {
          return Some(([], 0, true))
        }
        specificity += 100
      } else {
        id = text
        specificity += 10000
      }
    }
    compounds.push({ tag, id, classes, })
  }
  Some((compounds, specificity, false))
}

///|
// Comments and brace blocks are scanned once. None means resource limit.
fn svg_css_rules(source : String) -> Array[SvgCssRule]? {
  if source.length() > 262144 {
    return None
  }
  let chars = source.to_array()
  let clean = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '/' && i + 1 < chars.length() && chars[i + 1] == '*' {
      i += 2
      while i + 1 < chars.length() && !(chars[i] == '*' && chars[i + 1] == '/') {
        i += 1
      }
      if i + 1 >= chars.length() {
        break
      }
      i += 2
    } else {
      clean.write_char(chars[i])
      i += 1
    }
  }
  let css = clean.to_string().to_array()
  let rules : Array[SvgCssRule] = []
  let mut pos = 0
  while pos < css.length() {
    let start = pos
    while pos < css.length() && css[pos] != '{' {
      pos += 1
    }
    if pos == css.length() {
      break
    }
    let prelude = svg_trim_space(String::from_array(css[start:pos]))
    let body_start = pos + 1
    let mut depth = 1
    pos += 1
    while pos < css.length() && depth > 0 {
      if css[pos] == '{' {
        depth += 1
      }
      if css[pos] == '}' {
        depth -= 1
      }
      pos += 1
    }
    if depth != 0 {
      break
    }
    if prelude.has_prefix("@") {
      continue
    }
    let declarations = parse_declarations(
      String::from_array(css[body_start:pos - 1]),
    )
    for raw in prelude.split(",") {
      match svg_css_selector(svg_trim_space(raw.to_owned())) {
        Some((selector, specificity, limited)) => {
          if limited || rules.length() >= 2048 {
            return None
          }
          rules.push({
            selector,
            specificity,
            order: rules.length(),
            declarations,
          })
        }
        None => ()
      }
    }
  }
  Some(rules)
}

///|
priv struct SvgCssWork {
  mut used : Int32
  limit : Int32
  mut exhausted : Bool
}

///|
fn svg_css_compound_matches(
  compound : SvgCssCompound,
  node : SvgNode,
  classes : Map[String, Bool]?,
  work : SvgCssWork,
) -> Bool {
  if work.used >= work.limit {
    work.exhausted = true
    return false
  }
  work.used += 1
  if compound.tag != "" && compound.tag != node.name {
    return false
  }
  if compound.id != "" && node.attributes.get("id").unwrap_or("") != compound.id {
    return false
  }
  for class in compound.classes {
    match classes {
      Some(set) => if !set.contains(class) { return false }
      None => return false
    }
  }
  true
}

///|
fn svg_css_rule_matches(
  rule : SvgCssRule,
  node_index : Int32,
  tree : SvgTree,
  class_sets : Array[Map[String, Bool]?],
  work : SvgCssWork,
) -> Bool {
  let last = rule.selector.length() - 1
  if !svg_css_compound_matches(
      rule.selector[last],
      tree.nodes[node_index],
      class_sets[node_index],
      work,
    ) {
    return false
  }
  let mut index = last - 1
  let mut parent = tree.nodes[node_index].parent
  while index >= 0 {
    match parent {
      None => return false
      Some(p) => {
        if svg_css_compound_matches(
            rule.selector[index],
            tree.nodes[p],
            class_sets[p],
            work,
          ) {
          index -= 1
        }
        parent = tree.nodes[p].parent
      }
    }
  }
  true
}

///|
fn svg_css_index_add(
  index : Map[String, Array[Int32]],
  key : String,
  rule : Int32,
) -> Unit {
  match index.get(key) {
    Some(list) => list.push(rule)
    None => index[key] = [rule]
  }
}

///|
/// Parse an SVG tree and apply its embedded stylesheet subset. Stylesheets
/// use bounded type/id/class/descendant rules; '>' follows upstream and means
/// descendant. No CSS URL is fetched. See README for resource limits.
pub fn parse_styled_tree(
  data : Bytes,
  max_depth~ : Int32 = 256,
  max_nodes~ : Int32 = 1_048_576,
  max_style_matches~ : Int32 = 4_194_304,
) -> SvgStyledTree raise SvgTreeError {
  let styles : Array[String] = []
  let tree = svg_parse_tree(data, max_depth, max_nodes, Some(styles))
  let sheets : Array[Map[String, String]?] = Array::make(
    tree.nodes.length(),
    None,
  )
  if styles.is_empty() {
    return { tree, sheets, }
  }
  let source = styles.join("\n")
  let rules = match svg_css_rules(source) {
    Some(rules) => rules
    None => {
      tree.warnings.push(
        "svg: stylesheet resource limit reached; styles not applied",
      )
      return { tree, sheets, }
    }
  }
  let class_sets : Array[Map[String, Bool]?] = []
  let class_lists : Array[Array[String]?] = []
  for node in tree.nodes {
    let raw = node.attributes.get("class").unwrap_or("")
    if raw.length() > 4096 {
      tree.warnings.push(
        "svg: class resource limit reached; styles not applied",
      )
      return { tree, sheets, }
    }
    if raw == "" {
      class_sets.push(None)
      class_lists.push(None)
      continue
    }
    let words = svg_css_words(raw, false)
    let unique : Array[String] = []
    let set : Map[String, Bool] = Map([])
    for word in words {
      if !set.contains(word) {
        set[word] = true
        unique.push(word)
      }
    }
    class_sets.push(Some(set))
    class_lists.push(Some(unique))
  }
  let by_id : Map[String, Array[Int32]] = Map([])
  let by_class : Map[String, Array[Int32]] = Map([])
  let by_tag : Map[String, Array[Int32]] = Map([])
  let others : Array[Int32] = []
  for i, rule in rules {
    let last = rule.selector[rule.selector.length() - 1]
    if last.id != "" {
      svg_css_index_add(by_id, last.id, i)
    } else if !last.classes.is_empty() {
      svg_css_index_add(by_class, last.classes[0], i)
    } else if last.tag != "" {
      svg_css_index_add(by_tag, last.tag, i)
    } else {
      others.push(i)
    }
  }
  let budget = if max_style_matches > 0 {
    Int32::min(max_style_matches, 4_194_304)
  } else {
    4_194_304
  }
  let mut matches = 0
  let mut exhausted = false
  let work : SvgCssWork = { used: 0, limit: 262144, exhausted: false, }
  let mut declarations_applied = 0
  let mut declarations_exhausted = false
  for node_index, node in tree.nodes {
    if node.name == "#text" {
      continue
    }
    let hits : Array[Int32] = []
    fn evaluate(candidates : Array[Int32]) -> Unit {
      for index in candidates {
        if matches >= budget {
          exhausted = true
          break
        }
        matches += 1
        if svg_css_rule_matches(
            rules[index],
            node_index,
            tree,
            class_sets,
            work,
          ) {
          hits.push(index)
        }
        if work.exhausted {
          break
        }
      }
    }
    let id = node.attributes.get("id").unwrap_or("")
    if id != "" {
      evaluate(by_id.get(id).unwrap_or([]))
    }
    match class_lists[node_index] {
      Some(classes) =>
        for class in classes {
          if !exhausted && !work.exhausted {
            evaluate(by_class.get(class).unwrap_or([]))
          }
        }
      None => ()
    }
    if !exhausted && !work.exhausted {
      evaluate(by_tag.get(node.name).unwrap_or([]))
    }
    if !exhausted && !work.exhausted {
      evaluate(others)
    }
    if !hits.is_empty() {
      hits.sort_by((a, b) => {
        let comparison = rules[a].specificity.compare(rules[b].specificity)
        if comparison == 0 {
          rules[a].order.compare(rules[b].order)
        } else {
          comparison
        }
      })
      let sheet : Map[String, String] = Map([])
      for index in hits {
        for (key, value) in rules[index].declarations {
          if declarations_applied >= 262144 {
            declarations_exhausted = true
            break
          }
          declarations_applied += 1
          sheet[key] = value
        }
        if declarations_exhausted {
          break
        }
      }
      sheets[node_index] = Some(sheet)
    }
    if work.exhausted || declarations_exhausted {
      tree.warnings.push(
        "svg: stylesheet work limit reached; remaining styles were not applied",
      )
      break
    }
    if exhausted {
      tree.warnings.push(
        "svg: style match limit reached; remaining styles were not applied",
      )
      break
    }
  }
  { tree, sheets, }
}

///|
/// Resolve one declared property: inline style, stylesheet, then attribute.
/// Returns None for missing nodes/properties; no inheritance is performed.
pub fn SvgStyledTree::declared(
  self : SvgStyledTree,
  node : Int32,
  name : String,
) -> String? {
  if node < 0 ||
    node >= self.tree.nodes.length() ||
    node >= self.sheets.length() {
    return None
  }
  let element = self.tree.nodes[node]
  let inline = element.attributes.get("style").unwrap_or("")
  if inline != "" {
    // Walk declarations lazily: building the full pair array can amplify a
    // large inline style even when the first matching property is sufficient.
    for raw in inline.split(";") {
      match raw.find(":") {
        Some(pos) => {
          let key = svg_go_lower(svg_trim_space(raw[:pos].to_owned()))
          if key == name {
            let trimmed = svg_trim_space(raw[pos + 1:].to_owned())
            let value = if trimmed.has_suffix("!important") {
              svg_trim_space(trimmed[:trimmed.length() - 10].to_owned())
            } else {
              trimmed
            }
            return Some(value)
          }
        }
        None => ()
      }
    }
  }
  match self.sheets[node] {
    Some(sheet) =>
      match sheet.get(name) {
        Some(value) => return Some(value)
        None => ()
      }
    None => ()
  }
  match element.attributes.get(name) {
    Some(value) => Some(svg_trim_space(value))
    None => None
  }
}
