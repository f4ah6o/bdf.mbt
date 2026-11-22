// SVG tree semantics adapted from shibukawa/bdf image/svg/svg.go at
// a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22 (MIT).
// See licenses/Shibukawa-bdf.txt.

///|
/// Hard cap on UTF-8 input bytes, applied before decoding or XML parsing.
pub const MAX_SVG_INPUT_BYTES : Int32 = 8_388_608

///|
/// Conservative limit on '=' bytes anywhere in input. Applied before XML
/// parsing to bound the dependency's quadratic duplicate-attribute checks.
pub const MAX_SVG_EQUALS : Int32 = 1024

///|
/// Conservative limit on '&' bytes, bounding XML reader pending events.
pub const MAX_SVG_REFERENCES : Int32 = 4096

///|
/// Namespace URIs are capped before NamespaceReader duplicates expanded keys.
pub const MAX_SVG_NAMESPACE_URI_UNITS : Int32 = 4096

///|
/// Return true iff encoding is ASCII case-insensitive "utf-8".
fn svg_is_utf8_encoding(encoding : String) -> Bool {
  encoding.length() == 5 &&
  (encoding[0] == 'u' || encoding[0] == 'U') &&
  (encoding[1] == 't' || encoding[1] == 'T') &&
  (encoding[2] == 'f' || encoding[2] == 'F') &&
  encoding[3] == '-' &&
  encoding[4] == '8'
}

///|
/// Match Go encoding/xml's version="1.0" and default UTF-8-only boundary.
fn svg_validate_xml_decl(
  version : String,
  encoding : String?,
) -> Unit raise SvgTreeError {
  if version != "" && version != "1.0" {
    raise SvgTreeInvalid("svg: unsupported XML version")
  }
  match encoding {
    Some(enc) =>
      if enc != "" && !svg_is_utf8_encoding(enc) {
        raise SvgTreeInvalid("svg: encoding is not supported")
      }
    None => ()
  }
}

///|
fn svg_check_namespace_budget(
  content : String,
  depth_limit : Int32,
  node_limit : Int32,
) -> Unit raise SvgTreeError {
  // Use the raw reader first: it does not concatenate URIs into attribute keys.
  // DTDs have already been rejected, so attribute values cannot expand entities.
  let reader = @xml.Reader::from_string(content)
  let stack : Array[String] = []
  let mut nodes = 0
  let mut pending_text = false
  while true {
    let event = reader.read_event() catch { _ => break }
    // NamespaceReader resolves this event before the main loop flushes text.
    // Check declarations and URIs first, then mirror retained-text node stops.
    match event.kind {
      Decl(version~, encoding~, ..) => svg_validate_xml_decl(version, encoding)
      Start(element) | Empty(element) =>
        for attr in element.attributes {
          if (attr.name == "xmlns" || attr.name.has_prefix("xmlns:")) &&
            attr.value.length() > MAX_SVG_NAMESPACE_URI_UNITS {
            raise SvgTreeInvalid("svg: namespace URI exceeds length limit")
          }
        }
      _ => ()
    }
    if !(event.kind is Text(_)) && pending_text {
      if nodes >= node_limit {
        break
      }
      nodes += 1
      pending_text = false
    }
    match event.kind {
      Start(element) | Empty(element) => {
        if stack.length() >= depth_limit || nodes >= node_limit {
          break
        }
        let name = element.name.split(":").last().unwrap().to_owned()
        if nodes == 0 && name != "svg" {
          break
        }
        nodes += 1
        if event.kind is Start(_) {
          stack.push(name)
        }
      }
      End(_) => ignore(stack.pop())
      Text(text) | CData(text) =>
        if !stack.is_empty() && text != "" {
          let name = stack[stack.length() - 1]
          if name == "text" ||
            name == "tspan" ||
            name == "textPath" ||
            name == "a" {
            pending_text = true
            if event.kind is CData(_) {
              if nodes >= node_limit {
                break
              }
              nodes += 1
              pending_text = false
            }
          }
        }
      Eof => break
      _ => ()
    }
  }
}

///|
/// An SVG element or text node, represented by indices in SvgTree.nodes.
/// Text nodes use the name "#text"; their attributes and children are empty.
pub(all) struct SvgNode {
  name : String
  attributes : Map[String, String]
  children : Array[Int32]
  parent : Int32?
  text : String
}

///|
/// A partial or complete SVG tree. The root is nodes[0]; ids map to the first
/// element with each nonempty id. Warnings describe stopped or omitted input.
pub(all) struct SvgTree {
  nodes : Array[SvgNode]
  ids : Map[String, Int32]
  warnings : Array[String]
}

///|
/// Invalid input, unsupported declarations, or a missing SVG root.
pub suberror SvgTreeError {
  SvgTreeInvalid(String)
}

///|
fn svg_flush_tree_text(
  nodes : Array[SvgNode],
  stack : Array[Int32],
  text : StringBuilder,
  warnings : Array[String],
  node_limit : Int32,
  styles : Array[String]?,
) -> Bool {
  let value = text.to_string()
  text.reset()
  if value == "" || stack.is_empty() {
    return true
  }
  let parent = stack[stack.length() - 1]
  if nodes[parent].name == "style" {
    match styles {
      Some(values) => values.push(value)
      None => ()
    }
    return true
  }
  if nodes.length() >= node_limit {
    warnings.push("svg: maximum nodes reached; remaining input was not read")
    return false
  }
  let index = nodes.length()
  nodes.push({
    name: "#text",
    attributes: Map([]),
    children: [],
    parent: Some(parent),
    text: value,
  })
  nodes[parent].children.push(index)
  true
}

///|
/// Parse UTF-8 SVG XML without DTDs or external resources. Depth and node
/// limits default to 256 and 1,048,576; positive values can lower those limits.
/// DOCTYPE is rejected before the XML reader, including inside comments/CDATA.
/// Malformed XML after an SVG root yields the already read tree and a warning.
/// Stylesheets and external URLs are not evaluated or loaded.
pub fn parse_tree(
  data : Bytes,
  max_depth~ : Int32 = 256,
  max_nodes~ : Int32 = 1_048_576,
) -> SvgTree raise SvgTreeError {
  svg_parse_tree(data, max_depth, max_nodes, None)
}

///|
fn svg_parse_tree(
  data : Bytes,
  max_depth : Int32,
  max_nodes : Int32,
  styles : Array[String]?,
) -> SvgTree raise SvgTreeError {
  if data.length() > MAX_SVG_INPUT_BYTES {
    raise SvgTreeInvalid("svg: input exceeds byte limit")
  }
  let mut equals = 0
  let mut references = 0
  for byte in data {
    if byte == b'=' {
      equals += 1
      if equals > MAX_SVG_EQUALS {
        raise SvgTreeInvalid("svg: input exceeds equals-sign limit")
      }
    } else if byte == b'&' {
      references += 1
      if references > MAX_SVG_REFERENCES {
        raise SvgTreeInvalid("svg: input exceeds reference limit")
      }
    }
  }
  let content = @utf8.decode(data[:], ignore_bom=true) catch {
    _ => raise SvgTreeInvalid("svg: input is not UTF-8")
  }
  if content.contains("<!DOCTYPE") {
    raise SvgTreeInvalid("svg: DOCTYPE is not allowed")
  }
  let depth_limit = if max_depth > 0 { Int32::min(max_depth, 256) } else { 256 }
  let node_limit = if max_nodes > 0 {
    Int32::min(max_nodes, 1_048_576)
  } else {
    1_048_576
  }
  svg_check_namespace_budget(content, depth_limit, node_limit)
  let nodes : Array[SvgNode] = []
  let ids : Map[String, Int32] = Map([])
  let warnings : Array[String] = []
  let stack : Array[Int32] = []
  let pending_text = StringBuilder()
  let reader = @xml.NamespaceReader::from_string(content)
  while true {
    let event = reader.read_event() catch {
      _ => {
        if !svg_flush_tree_text(
            nodes, stack, pending_text, warnings, node_limit, styles,
          ) {
          break
        }
        if nodes.is_empty() {
          raise SvgTreeInvalid("svg: invalid XML or no root")
        }
        warnings.push("svg: invalid XML; remaining input was not read")
        break
      }
    }
    if !(event.kind is Text(_)) &&
      !svg_flush_tree_text(
        nodes, stack, pending_text, warnings, node_limit, styles,
      ) {
      break
    }
    match event.kind {
      Start(element) | Empty(element) => {
        if stack.length() >= depth_limit {
          warnings.push(
            "svg: maximum depth reached; remaining input was not read",
          )
          break
        }
        if nodes.length() >= node_limit {
          warnings.push(
            "svg: maximum nodes reached; remaining input was not read",
          )
          break
        }
        let name = element.name.local_name
        if nodes.is_empty() && name != "svg" {
          raise SvgTreeInvalid("svg: no svg root element")
        }
        let attributes : Map[String, String] = Map([])
        for attribute in element.attributes {
          let local = attribute.name.local_name
          if local == "href" &&
            attribute.name.prefix is Some(_) &&
            attributes.contains("href") {
            continue
          }
          attributes[local] = attribute.value
        }
        let parent = if stack.is_empty() {
          None
        } else {
          Some(stack[stack.length() - 1])
        }
        let index = nodes.length()
        nodes.push({ name, attributes, children: [], parent, text: "", })
        match parent {
          Some(p) => nodes[p].children.push(index)
          None => ()
        }
        match attributes.get("id") {
          Some(id) if id != "" && !ids.contains(id) => ids[id] = index
          _ => ()
        }
        if event.kind is Start(_) {
          stack.push(index)
        }
      }
      End(_) => ignore(stack.pop())
      Text(text) | CData(text) =>
        if !stack.is_empty() {
          let parent = stack[stack.length() - 1]
          let name = nodes[parent].name
          if (name == "style" && styles is Some(_)) ||
            name == "text" ||
            name == "tspan" ||
            name == "textPath" ||
            name == "a" {
            pending_text.write_string(text)
            if event.kind is CData(_) {
              if !svg_flush_tree_text(
                  nodes, stack, pending_text, warnings, node_limit, styles,
                ) {
                break
              }
            }
          }
        }
      Decl(version~, encoding~, ..) => svg_validate_xml_decl(version, encoding)
      DocType(_) => raise SvgTreeInvalid("svg: DOCTYPE is not allowed")
      Eof => break
      _ => ()
    }
  }
  if nodes.is_empty() {
    raise SvgTreeInvalid("svg: no svg root element")
  }
  { nodes, ids, warnings, }
}
