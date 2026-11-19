///|
priv struct MarkdownTextIndex {
  content : @render.TextContent
  mut ranges : MarkdownTextRangesState
}

///|
priv enum MarkdownTextRangesState {
  Unchecked
  NonPreorder
  Indexed(MarkdownTextRanges)
}

///|
priv struct MarkdownTextRanges {
  subtree_ends : FixedArray[Int32]
  first_runs : FixedArray[Int32]
  run_ends : FixedArray[Int32]
}

///|
fn MarkdownTextIndex::new(content : @render.TextContent) -> MarkdownTextIndex {
  { content, ranges: Unchecked, }
}

///|
// The extractor appends nodes in preorder. If a caller provides a different
// order (or invalid parents), retain the bounded parent-walk fallback.
fn markdown_text_ranges(content : @render.TextContent) -> MarkdownTextRanges? {
  let nodes = content.nodes
  let subtree_ends = FixedArray::make(nodes.length(), nodes.length())
  let mut open = -1
  for index, node in nodes {
    while open >= 0 && open != node.parent {
      subtree_ends[open] = index
      open = nodes[open].parent
    }
    if node.parent >= 0 && open != node.parent {
      return None
    }
    open = index
  }
  let first_runs = FixedArray::make(nodes.length(), -1)
  let run_ends = FixedArray::make(nodes.length(), 0)
  for index, run in content.runs {
    if run.node >= 0 && run.node < nodes.length() {
      if first_runs[run.node] < 0 {
        first_runs[run.node] = index
      }
      run_ends[run.node] = index + 1
    }
  }
  for index = nodes.length() - 1; index >= 0; index = index - 1 {
    let parent = nodes[index].parent
    let start = first_runs[index]
    if parent >= 0 && start >= 0 {
      let first = first_runs[parent]
      first_runs[parent] = if first < 0 {
        start
      } else {
        Int32::min(start, first)
      }
      run_ends[parent] = Int32::max(run_ends[parent], run_ends[index])
    }
  }
  Some({ subtree_ends, first_runs, run_ends, })
}

///|
fn MarkdownTextIndex::ranges(self : MarkdownTextIndex) -> MarkdownTextRanges? {
  match self.ranges {
    Indexed(ranges) => Some(ranges)
    NonPreorder => None
    Unchecked =>
      match markdown_text_ranges(self.content) {
        Some(ranges) => {
          self.ranges = Indexed(ranges)
          Some(ranges)
        }
        None => {
          self.ranges = NonPreorder
          None
        }
      }
  }
}

///|
fn MarkdownTextIndex::children(
  self : MarkdownTextIndex,
  parent : Int32,
) -> Array[Int32] {
  let children = []
  let nodes = self.content.nodes
  if parent >= 0 && parent < nodes.length() && self.ranges() is Some(ranges) {
    let end = ranges.subtree_ends[parent]
    for child = parent + 1; child < end; child = ranges.subtree_ends[child] {
      children.push(child)
    }
  } else {
    for index, node in nodes {
      if node.parent == parent {
        children.push(index)
      }
    }
  }
  children
}

///|
fn node_contains(
  nodes : Array[@render.TextNode],
  start : Int32,
  target : Int32,
) -> Bool {
  let mut index = start
  let mut steps = 0
  while index >= 0 && index < nodes.length() && steps < nodes.length() {
    if index == target {
      return true
    }
    index = nodes[index].parent
    steps += 1
  }
  false
}

///|
fn MarkdownTextIndex::runs_for(
  self : MarkdownTextIndex,
  target : Int32,
  include_empty~ : Bool = false,
) -> Array[@render.TextRun] {
  let result = []
  let content = self.content
  if target >= 0 && target < content.nodes.length() {
    match self.ranges() {
      Some(ranges) => {
        let first = ranges.first_runs[target]
        let end = ranges.run_ends[target]
        let subtree_end = ranges.subtree_ends[target]
        // Other subtrees' runs can occur between these bounds. Filter them
        // while retaining the original run order and empty styling boundaries.
        for index = first; index >= 0 && index < end; index = index + 1 {
          let run = content.runs[index]
          if run.node >= target &&
            run.node < subtree_end &&
            (include_empty || run.text != "") {
            result.push(run)
          }
        }
      }
      None =>
        for run in content.runs {
          if (include_empty || run.text != "") &&
            node_contains(content.nodes, run.node, target) {
            result.push(run)
          }
        }
    }
  }
  result
}
