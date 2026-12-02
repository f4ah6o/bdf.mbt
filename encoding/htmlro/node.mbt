// Tree links ported from Go html.Node; BSD attribution in LICENSE.

///|
#derive(Eq, Debug)
pub enum NodeKind {
  Document
  Element
  TextNode
  CommentNode
  DoctypeNode
  ScopeMarker
}

///|
#derive(Eq, Debug)
pub(all) struct Attribute {
  namespace_uri : String
  key : String
  value : String
}

///|
struct Node {
  node_type : NodeKind
  atom : String
  mut data : String
  mut namespace_uri : String
  attrs : Array[Attribute]
  mut parent_node : Node?
  mut first_child : Node?
  mut last_child : Node?
  mut prev_sibling : Node?
  mut next_sibling : Node?
}

///|
pub impl Eq for Node with fn equal(a, b) {
  physical_equal(a, b)
}

///|
fn new_node(
  node_type : NodeKind,
  data~ : String = "",
  atom~ : String = "",
  namespace_uri~ : String = "",
  attrs~ : Array[Attribute] = [],
) -> Node {
  {
    node_type,
    data,
    atom,
    namespace_uri,
    attrs: attrs.copy(),
    parent_node: None,
    first_child: None,
    last_child: None,
    prev_sibling: None,
    next_sibling: None,
  }
}

///|
pub fn Node::element(
  name : String,
  namespace_uri~ : String = "",
  attributes~ : Array[Attribute] = [],
) -> Node {
  new_node(
    Element,
    data=name,
    atom=atom_lookup(name),
    namespace_uri~,
    attrs=attributes,
  )
}

///|
pub fn Node::kind(n : Node) -> NodeKind {
  n.node_type
}

///|
pub fn Node::data(n : Node) -> String {
  n.data
}

///|
pub fn Node::namespace_uri(n : Node) -> String {
  n.namespace_uri
}

///|
pub fn Node::attributes(n : Node) -> Array[Attribute] {
  n.attrs.copy()
}

///|
pub fn Node::parent(n : Node) -> Node? {
  n.parent_node
}

///|
pub fn Node::children(n : Node) -> Array[Node] {
  let out = []
  let mut child = n.first_child
  while child is Some(c) {
    out.push(c)
    child = c.next_sibling
  }
  out
}

///|
fn Node::append_child(n : Node, child : Node) -> Unit {
  n.insert_before(child, None)
}

///|
fn Node::insert_before(n : Node, child : Node, before : Node?) -> Unit {
  // Internal construction only. External callers cannot mutate links.
  assert_fail_if_attached(child)
  let previous = match before {
    Some(b) => b.prev_sibling
    None => n.last_child
  }
  child.parent_node = Some(n)
  child.prev_sibling = previous
  child.next_sibling = before
  match previous {
    Some(p) => p.next_sibling = Some(child)
    None => n.first_child = Some(child)
  }
  match before {
    Some(b) => b.prev_sibling = Some(child)
    None => n.last_child = Some(child)
  }
}

///|
fn assert_fail_if_attached(n : Node) -> Unit {
  if n.parent_node != None || n.prev_sibling != None || n.next_sibling != None {
    abort("htmlro: attached internal node")
  }
}

///|
fn Node::remove_child(n : Node, child : Node) -> Unit {
  if child.parent_node != Some(n) {
    abort("htmlro: wrong internal parent")
  }
  match child.prev_sibling {
    Some(p) => p.next_sibling = child.next_sibling
    None => n.first_child = child.next_sibling
  }
  match child.next_sibling {
    Some(p) => p.prev_sibling = child.prev_sibling
    None => n.last_child = child.prev_sibling
  }
  child.parent_node = None
  child.prev_sibling = None
  child.next_sibling = None
}

///|
fn reparent_children(dst : Node, src : Node) -> Unit {
  while src.first_child is Some(c) {
    src.remove_child(c)
    dst.append_child(c)
  }
}

///|
fn clone_node(n : Node) -> Node {
  new_node(n.node_type, data=n.data, atom=n.atom, attrs=n.attrs)
}

///|
fn stack_index(s : Array[Node], n : Node) -> Int32 {
  let mut i = s.length() - 1
  while i >= 0 {
    if s[i] == n {
      return i
    }
    i -= 1
  }
  -1
}

///|
fn stack_remove(s : Array[Node], n : Node) -> Unit {
  let i = stack_index(s, n)
  if i >= 0 {
    s.remove(i) |> ignore
  }
}

///|
fn stack_contains(s : Array[Node], atom : String) -> Bool {
  s.any(n => n.atom == atom && n.namespace_uri == "")
}

///|
fn[T] truncate(a : Array[T], n : Int32) -> Unit {
  while a.length() > n {
    ignore(a.pop())
  }
}
