///|
/// Article selection is deliberately separate from the HTML block renderer.
/// It is a conservative reader heuristic, not an HTML5 tree builder or a full
/// port of go-readability. Offsets refer to Unicode scalar values, not bytes.
priv struct ArticleNode {
  tag : String
  parent : Int32
  start : Int32
  open_end : Int32
  mut _close_start : Int32
  mut end : Int32
  boundary : Bool
  excluded : Bool
  mut text : Int32
  mut links : Int32
  mut paragraphs : Int32
  mut score : Double
}

///|
fn article_space(ch : Char) -> Bool {
  ch == ' ' || ch == '\n' || ch == '\r' || ch == '\t' || ch == '\u{000C}'
}

///|
fn article_excluded(tag : String, attrs : String) -> Bool {
  [
    "script", "style", "nav", "aside", "footer", "form", "button", "input", "select",
    "textarea", "template",
  ].contains(tag) ||
  article_attr(attrs, "aria-hidden").to_lower() == "true" ||
  article_attr(attrs, "role").to_lower() == "navigation"
}

///|
fn article_nodes(chars : Array[Char]) -> Array[ArticleNode] {
  let nodes : Array[ArticleNode] = [
    {
      tag: "#root",
      parent: -1,
      start: 0,
      open_end: 0,
      _close_start: chars.length(),
      end: chars.length(),
      boundary: false,
      excluded: false,
      text: 0,
      links: 0,
      paragraphs: 0,
      score: 0.0,
    },
  ]
  let stack : Array[Int32] = [0]
  let void_tags = [
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param",
    "source", "track", "wbr",
  ]
  let mut i = 0
  while i < chars.length() {
    let parent = stack[stack.length() - 1]
    let raw = ["script", "style", "textarea", "title"].contains(
      nodes[parent].tag,
    )
    if raw {
      let closing = "</" + nodes[parent].tag
      let mut stop = i
      while stop < chars.length() {
        if chars[stop] == '<' &&
          stop + closing.length() <= chars.length() &&
          String::from_array(chars[stop:stop + closing.length()]).to_lower() ==
          closing &&
          (
            stop + closing.length() == chars.length() ||
            article_space(chars[stop + closing.length()]) ||
            chars[stop + closing.length()] == '>'
          ) {
          break
        }
        stop += 1
      }
      if stop > i {
        i = stop
        continue
      }
    }
    if chars[i] != '<' {
      let start = i
      while i < chars.length() && chars[i] != '<' {
        i += 1
      }
      nodes[parent].text += html_clean(
        String::from_array(chars[start:i]),
        false,
      ).length()
      continue
    }
    if i + 4 <= chars.length() && String::from_array(chars[i:i + 4]) == "<!--" {
      i += 4
      while i + 3 <= chars.length() &&
            String::from_array(chars[i:i + 3]) != "-->" {
        i += 1
      }
      i = (i + 3).min(chars.length())
      continue
    }
    let mut end = i + 1
    let mut quote : Char = '\u{0000}'
    while end < chars.length() {
      let ch = chars[end]
      if quote != '\u{0000}' {
        if ch == quote {
          quote = '\u{0000}'
        }
      } else if ch == '\'' || ch == '"' {
        quote = ch
      } else if ch == '>' {
        break
      }
      end += 1
    }
    if end == chars.length() {
      break
    }
    let token = String::from_array(chars[i + 1:end])
    let tc = token.to_array()
    let closing = !tc.is_empty() && tc[0] == '/'
    let begin = if closing { 1 } else { 0 }
    let mut n = begin
    while n < tc.length() && !article_space(tc[n]) && tc[n] != '/' {
      n += 1
    }
    let tag = String::from_array(tc[begin:n]).to_lower()
    if tag == "" || tag.has_prefix("!") || tag.has_prefix("?") {
      i = end + 1
      continue
    }
    if closing {
      let mut match_at = stack.length() - 1
      while match_at > 0 && nodes[stack[match_at]].tag != tag {
        match_at -= 1
      }
      if match_at > 0 {
        while stack.length() > match_at {
          let index = stack.pop().unwrap()
          nodes[index]._close_start = i
          nodes[index].end = if nodes[index].tag == tag { end + 1 } else { i }
        }
      }
    } else {
      // The common omitted paragraph/list end tags must not nest subsequent
      // blocks. Other malformed trees retain a conservative source-order tree.
      if (tag == "p" && nodes[parent].tag == "p") ||
        (tag == "li" && nodes[parent].tag == "li") {
        let old = stack.pop().unwrap()
        nodes[old]._close_start = i
        nodes[old].end = i
      }
      let parent = stack[stack.length() - 1]
      let attrs = token.to_lower()
      let hint = article_attr(attrs, "class") + " " + article_attr(attrs, "id")
      let words = String::from_array(
        hint
        .to_array()
        .map(fn(ch) {
          if article_space(ch) || ch == '-' || ch == '_' {
            ' '
          } else {
            ch
          }
        }),
      ).split(" ")
      let positive = words.any(fn(s) {
        ["article", "content", "entry", "post", "story", "main"].contains(
          s.to_owned(),
        )
      })
      let negative = words.any(fn(s) {
        [
          "comment", "comments", "sidebar", "advert", "advertisement", "social",
          "related", "menu", "nav", "footer", "ad", "ads",
        ].contains(s.to_owned())
      })
      let style = article_attr(attrs, "style")
        .replace(old=" ", new="")
        .replace(old="\t", new="")
        .replace(old="\n", new="")
      // Hidden MathML can be the accessible alternative to a visual formula.
      let hidden = article_has_attribute(attrs, "hidden") ||
        (
          !hint.contains("mwe-math") &&
          (
            style.contains("display:none") ||
            style.contains("visibility:hidden")
          )
        )
      let excluded = nodes[parent].excluded ||
        article_excluded(tag, attrs) ||
        negative ||
        hidden
      let score = if tag == "article" {
        25.0
      } else if tag == "main" {
        15.0
      } else if positive {
        10.0
      } else {
        0.0
      }
      nodes.push({
        tag,
        parent,
        start: i,
        open_end: end + 1,
        _close_start: chars.length(),
        end: chars.length(),
        boundary: tag == "article" || tag == "main" || positive,
        excluded,
        text: 0,
        links: 0,
        paragraphs: 0,
        score,
      })
      let index = nodes.length() - 1
      if void_tags.contains(tag) {
        nodes[index]._close_start = end + 1
        nodes[index].end = end + 1
      } else if stack.length() < 512 {
        stack.push(index)
      } else {
        // Do not attempt article extraction from an over-deep document.
        return []
      }
    }
    i = end + 1
  }
  for i = nodes.length() - 1; i > 0; i = i - 1 {
    let node = nodes[i]
    if node.excluded {
      continue
    }
    if node.tag == "a" {
      node.links = node.text
    }
    if node.tag == "p" && node.text >= 80 {
      node.paragraphs += 1
    }
    let p = node.parent
    nodes[p].text += node.text
    nodes[p].links += node.links
    nodes[p].paragraphs += node.paragraphs
    if node.tag == "p" && node.text >= 25 {
      let points = 1.0 + (node.text / 100).min(3).to_double()
      nodes[p].score += points
      if nodes[p].parent >= 0 {
        nodes[nodes[p].parent].score += points / 2.0
      }
    }
  }
  nodes
}

///|
/// Return a selected article with its ancestor tags, or the unmodified source.
/// The whole input is retained when confidence is low (including short notes).
fn article_source(source : String, mode : String) -> (String, Bool) {
  if mode == "none" {
    return (source, false)
  }
  let chars = source.to_array()
  let nodes = article_nodes(chars)
  let mut best = -1
  let mut best_score = 0.0
  for i = 1; i < nodes.length(); i = i + 1 {
    let node = nodes[i]
    if node.excluded ||
      !["article", "main", "section", "div", "body"].contains(node.tag) ||
      node.text < 25 {
      continue
    }
    let density = node.links.to_double() / node.text.to_double()
    if density >= 0.5 {
      continue
    }
    if mode == "auto" && (node.text < 140 || node.paragraphs == 0) {
      continue
    }
    let score = node.score * (1.0 - density)
    if score > best_score {
      best = i
      best_score = score
    }
  }
  if best < 0 || nodes[best].tag == "body" || best_score <= 0.0 {
    return (source, false)
  }
  // A high-scoring subsection must not discard its enclosing article's
  // introduction or later sections.
  let mut enclosing = nodes[best].parent
  while enclosing > 0 {
    if nodes[enclosing].boundary && !nodes[enclosing].excluded {
      best = enclosing
    }
    enclosing = nodes[enclosing].parent
  }
  // Keep ambiguous documents rather than discard another substantial section.
  if nodes[best].tag != "article" {
    for node in nodes {
      if node.tag == "p" &&
        !node.excluded &&
        node.text >= 140 &&
        (node.start < nodes[best].start || node.start >= nodes[best].end) &&
        node.links * 2 < node.text {
        return (source, false)
      }
    }
  }
  let ancestors : Array[Int32] = []
  let mut p = nodes[best].parent
  while p > 0 {
    ancestors.push(p)
    p = nodes[p].parent
  }
  let out = StringBuilder()
  for i = ancestors.length() - 1; i >= 0; i = i - 1 {
    let node = nodes[ancestors[i]]
    out.write_string(String::from_array(chars[node.start:node.open_end]))
  }
  // Preserve the original title without reintroducing scripts or navigation
  // from the head. Styles are read from the unmodified source by the caller.
  for node in nodes {
    if node.tag == "title" {
      out.write_string(String::from_array(chars[node.start:node.end]))
      break
    }
  }
  let selected = nodes[best]
  let mut cursor = selected.start
  for node in nodes {
    if node.excluded &&
      node.start >= cursor &&
      node.start >= selected.open_end &&
      node.end <= selected.end {
      out.write_string(String::from_array(chars[cursor:node.start]))
      cursor = node.end
    }
  }
  out.write_string(String::from_array(chars[cursor:selected.end]))
  for index in ancestors {
    out.write_string("</" + nodes[index].tag + ">")
  }
  (out.to_string(), true)
}

///|
// Scan actual attribute names, not substrings inside quoted values. HTML
// allows quoted, unquoted and boolean attributes; first duplicates win.
fn article_attribute(token : String, wanted : String) -> String? {
  let chars = token.to_array()
  let mut i = 0
  while i < chars.length() && !article_space(chars[i]) {
    i += 1
  }
  while i < chars.length() {
    while i < chars.length() && (article_space(chars[i]) || chars[i] == '/') {
      i += 1
    }
    let start = i
    while i < chars.length() &&
          !article_space(chars[i]) &&
          chars[i] != '=' &&
          chars[i] != '/' {
      i += 1
    }
    let name = String::from_array(chars[start:i]).to_lower()
    if i == start && i < chars.length() && chars[i] != '=' {
      i += 1
    }
    while i < chars.length() && article_space(chars[i]) {
      i += 1
    }
    let mut value = ""
    if i < chars.length() && chars[i] == '=' {
      i += 1
      while i < chars.length() && article_space(chars[i]) {
        i += 1
      }
      if i < chars.length() && (chars[i] == '\'' || chars[i] == '"') {
        let quote = chars[i]
        i += 1
        let value_start = i
        while i < chars.length() && chars[i] != quote {
          i += 1
        }
        value = String::from_array(chars[value_start:i])
        if i < chars.length() {
          i += 1
        }
      } else {
        let value_start = i
        while i < chars.length() && !article_space(chars[i]) {
          i += 1
        }
        value = String::from_array(chars[value_start:i])
      }
    }
    if name == wanted {
      return Some(value)
    }
  }
  None
}

///|
fn article_attr(token : String, name : String) -> String {
  article_attribute(token, name).unwrap_or("")
}

///|
fn article_has_attribute(token : String, name : String) -> Bool {
  article_attribute(token, name) is Some(_)
}
