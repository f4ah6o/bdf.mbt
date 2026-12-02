// Print semantics ported from shibukawa/bdf a5e4d7a (MIT), converter/xlsx/print.go.

///|
priv struct XlsxPrintAxis {
  positions : Array[Double]
  default_size : Double
}

///|
fn XlsxPrintAxis::pos(self : XlsxPrintAxis, index : Int32) -> Double {
  if index < self.positions.length() {
    self.positions[index]
  } else {
    self.positions.last().unwrap_or(0.0) +
    (index - self.positions.length() + 1).to_double() * self.default_size
  }
}

///|
fn XlsxPrintAxis::at(self : XlsxPrintAxis, index : Int32) -> Double {
  self.pos(index + 1) - self.pos(index)
}

///|
priv struct XlsxPrintNames {
  areas : Array[XlsxRange]
  title_rows : (Int32, Int32)?
  title_columns : (Int32, Int32)?
  title_scope : XlsxRange?
  keep_rows : Array[(Int32, Int32)]
}

///|
priv struct XlsxPrintArea {
  _range : XlsxRange
  rows : Array[(Int32, Int32)]
  columns : Array[(Int32, Int32)]
}

///|
priv struct XlsxPrintPlan {
  setup : XlsxPrintSetup
  rows : XlsxPrintAxis
  columns : XlsxPrintAxis
  names : XlsxPrintNames
  paper_width : Double
  paper_height : Double
  margins : Array[Double]
  mut scale : Double
  header_width : Double
  header_height : Double
  title_width : Double
  title_height : Double
  keep_rows : Array[(Int32, Int32)]
  areas : Array[XlsxPrintArea]
  pages : Array[(Int32, Int32, Int32)]
  warnings : Array[String]
}

///|
fn XlsxPrintPlan::row_titles(self : XlsxPrintPlan, first : Int32) -> Bool {
  match self.names.title_rows {
    Some((_, last)) =>
      first > last &&
      (match self.names.title_scope {
        None => true
        Some(scope) =>
          first.to_int64() >= scope.row_start &&
          first.to_int64() <= scope.row_end
      })
    None => false
  }
}

///|
fn xlsx_print_join_keep(
  groups : Array[(Int32, Int32)],
) -> Array[(Int32, Int32)] {
  let groups = groups.copy()
  groups.sort_by((a, b) => a.0.compare(b.0))
  let result : Array[(Int32, Int32)] = []
  for (start, last) in groups {
    if start < 0 || last < start || last >= 1048576 {
      continue
    }
    match result.last() {
      Some((previous, end)) if start <= end =>
        result[result.length() - 1] = (previous, Int32::max(end, last))
      _ => result.push((start, last))
    }
  }
  result
}

///|
fn XlsxPrintPlan::cut(
  self : XlsxPrintPlan,
  first : Int32,
  last : Int32,
  rows : Bool,
  limit : Int32,
) -> (Array[(Int32, Int32)], Bool) {
  let axis = if rows { self.rows } else { self.columns }
  let avail = if rows {
    (self.paper_height - self.margins[2] - self.margins[3]) / self.scale -
    self.header_height
  } else {
    (self.paper_width - self.margins[0] - self.margins[1]) / self.scale -
    self.header_width
  }
  let head = if rows { self.title_height } else { self.title_width }
  // Excel ignores manual breaks in Fit To mode, including during its scale search.
  let breaks = if self.setup.fit {
    []
  } else if rows {
    self.setup.row_breaks
  } else {
    self.setup.column_breaks
  }
  let room = fn(start) {
    let titles = if rows {
      self.row_titles(start)
    } else {
      match self.names.title_columns {
        Some((_, end)) => start > end
        None => false
      }
    }
    avail - (if titles { head } else { 0.0 })
  }
  let bands : Array[(Int32, Int32)] = []
  let mut bi = 0
  while bi < breaks.length() && breaks[bi] < first + 1 {
    bi += 1
  }
  let mut ki = 0
  while ki < self.keep_rows.length() && self.keep_rows[ki].0 < first {
    ki += 1
  }
  let mut start = first
  let mut used = 0.0
  let mut limit_at = room(first)
  for i in first..<=last {
    let size = axis.at(i)
    let mut brk = false
    while bi < breaks.length() && breaks[bi] <= i {
      brk = brk || breaks[bi] == i
      bi += 1
    }
    if rows && ki < self.keep_rows.length() && self.keep_rows[ki].0 == i {
      let end = self.keep_rows[ki].1
      ki += 1
      if end <= last {
        let need = axis.pos(end + 1) - axis.pos(i)
        if need <= room(i) + 0.01 && used + need > limit_at + 0.01 {
          brk = true
        }
      }
    }
    if i > start && (brk || used + size > limit_at + 0.01) {
      bands.push((start, i))
      if limit > 0 && bands.length() >= limit {
        return (bands, false)
      }
      if bands.length() > 16384 {
        return (bands, true)
      }
      start = i
      used = 0
      limit_at = room(i)
    }
    used += size
  }
  bands.push((start, last + 1))
  (bands, true)
}

///|
fn XlsxPrintPlan::fit_scale(
  self : XlsxPrintPlan,
  ranges : Array[XlsxRange],
) -> Double {
  let fit_w = if self.setup.has_setup { self.setup.fit_width } else { 1 }
  let fit_h = if self.setup.has_setup { self.setup.fit_height } else { 1 }
  let mut count = 0L
  let limited : Array[XlsxRange] = []
  for rg in ranges {
    limited.push(rg)
    count += rg.row_end -
      rg.row_start +
      (rg.column_end - rg.column_start).to_int64() +
      2L
    if count > 4194304L {
      break
    }
  }
  let fits = fn(percent : Int32) {
    self.scale = percent.to_double() / 100.0
    for rg in limited {
      if fit_h > 0 &&
        !self.cut(rg.row_start.to_int(), rg.row_end.to_int(), true, fit_h).1 {
        return false
      }
      if fit_w > 0 && !self.cut(rg.column_start, rg.column_end, false, fit_w).1 {
        return false
      }
    }
    true
  }
  let mut low = 10
  let mut high = 100
  while low < high {
    let mid = (low + high + 1) / 2
    if fits(mid) {
      low = mid
    } else {
      high = mid - 1
    }
  }
  low.to_double() / 100.0
}

///|
fn xlsx_plan_print(
  setup : XlsxPrintSetup,
  names : XlsxPrintNames,
  rows : XlsxPrintAxis,
  columns : XlsxPrintAxis,
  used_row : Int32,
  used_column : Int32,
  mdw : Double,
  locale : String,
  paper : String,
) -> XlsxPrintPlan {
  let warnings : Array[String] = []
  let (base_w, base_h) = match xlsx_print_paper_size(setup.paper) {
    Some(size) => size
    None => {
      if setup.paper != 0 {
        warnings.push(
          "paper size \{setup.paper} is not known; the default paper is used",
        )
      }
      let default = xlsx_print_paper_name(paper).unwrap_or(
        if locale == "ja" {
          9
        } else {
          1
        },
      )
      xlsx_print_paper_size(default).unwrap()
    }
  }
  let custom = setup.paper_width > 0 && setup.paper_height > 0
  let w = if custom { Double::min(setup.paper_width, 14400.0) } else { base_w }
  let h = if custom { Double::min(setup.paper_height, 14400.0) } else { base_h }
  let (paper_width, paper_height) = if setup.landscape {
    (h, w)
  } else {
    (w, h)
  }
  let margins = setup.margins.copy()
  if margins[0] + margins[1] > paper_width - 36 {
    margins[0] = 0
    margins[1] = 0
  }
  if margins[2] + margins[3] > paper_height - 36 {
    margins[2] = 0
    margins[3] = 0
  }
  let title_rows = match names.title_rows {
    Some((first, last)) if first < 1048576 && first <= last =>
      Some((first, Int32::min(last, 1048575)))
    _ => None
  }
  let title_columns = match names.title_columns {
    Some((first, last)) if first < 16384 && first <= last =>
      Some((first, Int32::min(last, 16383)))
    _ => None
  }
  let names = { ..names, title_rows, title_columns, }
  let keep_rows = names.keep_rows.copy()
  match (title_rows, names.title_scope) {
    (Some((first, last)), Some(scope)) if last.to_int64() < scope.row_end =>
      keep_rows.push((first, last + 1))
    _ => ()
  }
  let title_height = match title_rows {
    Some((first, last)) => rows.pos(last + 1) - rows.pos(first)
    None => 0.0
  }
  let title_width = match title_columns {
    Some((first, last)) => columns.pos(last + 1) - columns.pos(first)
    None => 0.0
  }
  let header_height = if setup.headings {
    if rows.default_size > 0 {
      rows.default_size
    } else {
      15.0
    }
  } else {
    0.0
  }
  let digits = (Int32::max(used_row, 0) + 1).to_string().length()
  let header_width = if setup.headings {
    (Int32::max(digits, 3).to_double() * mdw + 12.0) * 0.75
  } else {
    0.0
  }
  let result : XlsxPrintPlan = {
    setup,
    rows,
    columns,
    names,
    paper_width,
    paper_height,
    margins,
    scale: 1,
    header_width,
    header_height,
    title_width,
    title_height,
    keep_rows: xlsx_print_join_keep(keep_rows),
    areas: [],
    pages: [],
    warnings,
  }
  let ranges : Array[XlsxRange] = []
  for area in names.areas {
    let row_end = if area.row_start == 0L && area.row_end == 1048575L {
      used_row.to_int64()
    } else {
      area.row_end
    }
    let column_end = if area.column_start == 0 && area.column_end == 16383 {
      used_column
    } else {
      area.column_end
    }
    if area.row_start <= row_end && area.column_start <= column_end {
      ranges.push({ ..area, row_end, column_end, })
    }
  }
  if names.areas.is_empty() && used_row >= 0 && used_column >= 0 {
    ranges.push({
      row_start: 0L,
      row_end: used_row.to_int64(),
      column_start: 0,
      column_end: used_column,
    })
  }
  if setup.fit {
    result.scale = result.fit_scale(ranges)
  } else if setup.scale > 0 {
    result.scale = Double::min(Double::max(setup.scale / 100.0, 0.1), 4.0)
  }
  let mut room = 16384
  for rg in ranges {
    if room <= 0 {
      break
    }
    let (cut_rows, _) = result.cut(
      rg.row_start.to_int(),
      rg.row_end.to_int(),
      true,
      0,
    )
    let (cut_columns, _) = result.cut(rg.column_start, rg.column_end, false, 0)
    if cut_rows.is_empty() || cut_columns.is_empty() {
      continue
    }
    let nr = cut_rows.length()
    let nc = cut_columns.length()
    let kept_rows = if nr * nc > room {
      warnings.push(
        "its print areas take more than 16384 pages; the rest are left out",
      )
      if room < nc {
        break
      }
      cut_rows[:room / nc].to_owned()
    } else {
      cut_rows
    }
    room -= kept_rows.length() * nc
    let index = result.areas.length()
    result.areas.push({ _range: rg, rows: kept_rows, columns: cut_columns, })
    if setup.over_then_down {
      for i in 0..<kept_rows.length() {
        for j in 0..<nc {
          result.pages.push((index, i, j))
        }
      }
    } else {
      for j in 0..<nc {
        for i in 0..<kept_rows.length() {
          result.pages.push((index, i, j))
        }
      }
    }
  }
  result
}
