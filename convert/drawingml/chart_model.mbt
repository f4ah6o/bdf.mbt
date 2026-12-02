// Adapted from bdf-go a5e4d7a6 DrawingML chart.go (MIT).
// Copyright and permission notice: ../../compat/shared_chart/UPSTREAM-LICENSE.
// Fixed shibukawa/bdf a5e4d7a6 drawingml/chart.go (MIT).

///|
pub(all) struct ChartNode {
  name : String
  attrs : Map[String, String]
  text : String
  children : Array[ChartNode]
}

///|
pub fn ChartNode::child(self : ChartNode, name : String) -> ChartNode? {
  for child in self.children {
    if child.name == name {
      return Some(child)
    }
  }
  None
}

///|
pub fn ChartNode::attr(
  self : ChartNode,
  name : String,
  default~ : String = "",
) -> String {
  self.attrs.get(name).unwrap_or(default)
}

///|
pub fn ChartNode::content(self : ChartNode) -> String {
  let out = StringBuilder()
  out.write_string(self.text)
  for child in self.children {
    out.write_string(child.content())
  }
  out.to_string()
}

///|
pub fn ChartNode::children_named(
  self : ChartNode,
  name : String,
) -> Array[ChartNode] {
  self.children.filter(child => child.name == name)
}

///|
pub fn chart_child(node : ChartNode?, name : String) -> ChartNode? {
  match node {
    Some(n) => n.child(name)
    None => None
  }
}

///|
pub fn chart_attr(node : ChartNode?, name : String, default : String) -> String {
  match node {
    Some(n) => n.attr(name, default~)
    None => default
  }
}

///|
pub fn chart_path(node : ChartNode?, path : Array[String]) -> ChartNode? {
  let mut out = node
  for name in path {
    out = chart_child(out, name)
  }
  out
}

///|
pub fn chart_content(node : ChartNode?) -> String {
  match node {
    Some(n) => n.content()
    None => ""
  }
}

///|
pub(all) struct ChartSeries {
  idx : Int32
  name : String
  cats : Array[String]
  vals : Array[Double]
  xs : Array[Double]
  sp_pr : ChartNode?
  d_pts : Map[Int32, ChartNode]
  marker : ChartNode?
  d_lbls : ChartNode?
  format : String
}

///|
pub(all) struct ChartPlot {
  kind : String
  horizontal : Bool
  grouping : String
  vary : Bool
  series : Array[ChartSeries]
  gap : Double
  overlap : Double
  hole : Double
  first_ang : Double
  d_lbls : ChartNode?
  markers : Bool
  node : ChartNode
}

///|
pub(all) struct ChartModel {
  root : ChartNode
  chart : ChartNode
  plot_area : ChartNode
  plots : Array[ChartPlot]
  base : ChartNode?
  warnings : Array[String]
}

///|
pub(all) struct ChartTextStyle {
  family : String
  size : Double
  weight : Int32
  italic : Bool
  color : UInt32
  spacing : Double
}

///|
pub(all) struct ChartRenderOptions {
  theme : Map[String, UInt32]
  default_family : String
  measure : (ChartTextStyle, String) -> Double
  ascent : (ChartTextStyle) -> Double
  descent : (ChartTextStyle) -> Double
  label : (
    @core.ObjectBuilder,
    ChartTextStyle,
    String,
    Double,
    Double,
    String,
    String,
  ) -> Unit raise
  title_vertical_metrics : (ChartTextStyle, Char) -> (Double, Double)
  title_runs : (@core.ObjectBuilder, ChartTextStyle, String) -> Array[
    (Int32, String, Double),
  ] raise
  figure : Bool
  // Opt in to preserving legacy XLSX axis-title text; false matches fixed Go.
  axis_title_embedded : Bool
  draw_axis_titles : Bool
  table_id : String
}

///|
fn chart_int(node : ChartNode?, key : String, default : Int32) -> Int32 {
  @string.parse_int(chart_attr(node, key, "")) catch {
    _ => default
  }
}

///|
fn chart_double(node : ChartNode?, key : String, default : Double) -> Double {
  let value = @string.parse_double(chart_attr(node, key, "")) catch {
    _ => default
  }
  if value.is_nan() || value.is_inf() {
    default
  } else {
    value
  }
}

///|
fn chart_count(cache : ChartNode) -> Int32 {
  let mut count = chart_int(cache.child("ptCount"), "val", 0)
  for pt in cache.children_named("pt") {
    let index = chart_int(Some(pt), "idx", 0)
    if index >= 1048576 {
      count = 1048576
    } else if index >= 0 {
      count = count.max(index + 1)
    }
  }
  count.max(0).min(1048576)
}

///|
pub fn chart_strings(node : ChartNode?) -> Array[String] {
  guard node is Some(node) else { return [] }
  if node.child("v") is Some(v) {
    return [v.content()]
  }
  let mut cache : ChartNode? = None
  for name in ["strRef", "numRef", "multiLvlStrRef", "strLit", "numLit"] {
    if node.child(name) is Some(reference) {
      cache = Some(reference)
      if reference.child("strCache") is Some(c) {
        cache = Some(c)
      } else if reference.child("numCache") is Some(c) {
        cache = Some(c)
      } else if reference.child("multiLvlStrCache") is Some(c) {
        cache = c.child("lvl")
      }
      break
    }
  }
  guard cache is Some(cache) else { return [] }
  let out = Array::make(chart_count(cache), "")
  for pt in cache.children_named("pt") {
    let i = chart_int(Some(pt), "idx", -1)
    if i >= 0 && i < out.length() {
      out[i] = chart_content(pt.child("v"))
    }
  }
  out
}

///|
pub fn chart_numbers(node : ChartNode?) -> (Array[Double], String) raise {
  let (values, format, _) = chart_cached_numbers(node)
  (values, format)
}

///|
fn chart_cached_numbers(
  node : ChartNode?,
  scatter_x~ : Bool = false,
  fallback_y~ : Bool = false,
) -> (Array[Double], String, Bool) raise {
  let cache = match chart_child(node, "numRef") {
    Some(reference) => reference.child("numCache")
    None => chart_child(node, "numLit")
  }
  guard cache is Some(cache) else { return ([], "", false) }
  let out = Array::make(chart_count(cache), 0.0 / 0.0)
  let mut outside_shared_range = false
  for pt in cache.children_named("pt") {
    let i = chart_int(Some(pt), "idx", -1)
    if i >= 0 && i < out.length() {
      out[i] = @string.parse_double(
        chart_content(pt.child("v")).trim().to_owned(),
      ) catch {
        _ => 0.0 / 0.0
      }
      if out[i].is_inf() || out[i].abs() > 1000000000000.0 {
        if fallback_y || (scatter_x && !out[i].is_inf()) {
          outside_shared_range = true
        } else {
          raise DrawingmlInvalid("chart numeric value bound")
        }
      }
    }
  }
  (out, chart_content(cache.child("formatCode")), outside_shared_range)
}

///|
// Fixed Go paints a bar's fill and outline with no shadow argument. Only
// admit the verified series shadow forms, leaving other effects on fallback.
fn chart_supported_bar_shadow_dag(dag : ChartNode) -> Bool {
  guard dag.attrs.is_empty() && dag.text.is_empty() && dag.children is [effect] else {
    return false
  }
  let shadow = if effect.name == "cont" {
    guard effect.attrs.length() == 2 &&
      effect.attr("name") != "" &&
      effect.attr("type") == "sib" &&
      effect.text.is_empty() &&
      effect.children is [shadow] else {
      return false
    }
    shadow
  } else {
    effect
  }
  chart_supported_bar_outer_shadow(shadow)
}

///|
fn chart_supported_bar_outer_shadow(shadow : ChartNode) -> Bool {
  guard shadow.name == "outerShdw" &&
    shadow.attrs.length() == 3 &&
    shadow.text.is_empty() &&
    shadow.children is [color] &&
    color.name == "srgbClr" &&
    color.attrs.length() == 1 &&
    color.text.is_empty() &&
    color.children.is_empty() &&
    chart_gradient_hex_rgb(color.attr("val")) is Some(_) else {
    return false
  }
  let blur = @string.parse_int64(shadow.attr("blurRad")) catch {
    _ => return false
  }
  let distance = @string.parse_int64(shadow.attr("dist")) catch {
    _ => return false
  }
  let direction = @string.parse_int(shadow.attr("dir")) catch {
    _ => return false
  }
  blur >= 0L &&
  blur <= 12700000000000L &&
  distance >= 0L &&
  distance <= 12700000000000L &&
  direction >= 0 &&
  direction < 21600000
}

///|
pub fn parse_chart(root : ChartNode) -> ChartModel? raise {
  let pending : Array[(ChartNode, Int32, Bool, String)] = [
    (root, 0, true, root.name),
  ]
  let chart_title_path = ["chart", "title", "tx", "rich"]
  let mut nodes = 0
  let mut text_bytes = 0
  let mut has_gradient = false
  let mut has_area_gradient = false
  let mut has_shadow_list = false
  let mut has_bar_group_fill = false
  while !pending.is_empty() {
    let (node, depth, title_path, fill_path) = pending.pop().unwrap()
    nodes += 1
    text_bytes += node.text.length()
    if nodes > 100000 || depth > 128 || text_bytes > 4194304 {
      raise DrawingmlInvalid("chart XML tree budget")
    }
    if ["blipFill", "pattFill"].contains(node.name) ||
      (
        node.name == "effectDag" &&
        (
          fill_path != "barSeriesEffect" ||
          !chart_supported_bar_shadow_dag(node)
        )
      ) {
      return None // Unsupported semantics retain the caller's existing route.
    }
    if node.name == "effectLst" && !node.children.is_empty() {
      guard fill_path == "barSeriesShadowList" &&
        node.attrs.is_empty() && node.text.is_empty() &&
        node.children is [shadow] &&
        chart_supported_bar_outer_shadow(shadow) else { return None }
      has_shadow_list = true
    }
    if node.name == "gradFill" {
      let gradient = match fill_path {
        "gradient" => chart_gradient(node)
        "backgroundGradient" | "areaGradient" => chart_srgb_gradient(node)
        _ => None
      }
      guard gradient is Some(_) else { return None }
      has_gradient = true
      if fill_path == "areaGradient" {
        has_area_gradient = true
      }
    }
    if fill_path == "backgroundStyle" &&
      node.child("gradFill") is Some(_) &&
      !chart_background_outline_supported(node) {
      return None
    }
    if fill_path == "chartSpace" || fill_path == "plotArea" {
      let styles = node.children_named("spPr")
      if styles.length() > 1 &&
        styles.any(style => style.child("gradFill") is Some(_)) {
        return None
      }
    }
    if fill_path == "barSeries" || fill_path == "areaSeries" {
      let styles = node.children_named("spPr")
      if styles.length() > 1 && styles.any(style => {
        if fill_path == "barSeries" {
          style.child("effectDag") is Some(_) || chart_has_nonempty_effect_list(Some(style))
        } else {
          style.child("gradFill") is Some(_)
        }
      }) {
        return None
      }
    }
    if fill_path == "barSeriesStyle" {
      let shadow_lists = node.children_named("effectLst")
      let shadow_dags = node.children_named("effectDag")
      if (!shadow_dags.is_empty() &&
        (shadow_dags.length() > 1 || !shadow_lists.is_empty())) ||
        (shadow_lists.length() > 1 &&
          shadow_lists.any(list => !list.children.is_empty())) {
        return None
      }
    }
    if fill_path is ("barSeriesStyle" | "barStyle") &&
      node.child("grpFill") is Some(_) {
      has_bar_group_fill = true
    }
    if fill_path is ("barSeriesStyle" | "barStyle" | "areaSeriesStyle") &&
      node.child("gradFill") is Some(_) {
      let choices = node.children.filter(child => {
        ["gradFill", "solidFill", "noFill", "grpFill"].contains(child.name)
      })
      if choices.length() != 1 {
        return None
      }
    }
    if node.name == "rich" &&
      !chart_simple_rich(node) &&
      !(title_path && chart_supported_rich_title(node)) {
      return None
    }
    for child in node.children {
      let in_title = title_path &&
        depth < chart_title_path.length() &&
        child.name == chart_title_path[depth]
      pending.push(
        (child, depth + 1, in_title, chart_gradient_path(fill_path, child.name)),
      )
    }
  }
  guard root.child("chart") is Some(chart) else { return None }
  guard chart.child("plotArea") is Some(plot_area) else { return None }
  let requires_single_plot = has_area_gradient || has_shadow_list
  let fallback_y = requires_single_plot || chart_zero_pie_explosions(root) > 0
  if requires_single_plot {
    // Reject other structures before interpreting their series values.
    let kind = if has_area_gradient { "areaChart" } else { "barChart" }
    guard root.children_named("chart").length() == 1 &&
      chart.children_named("plotArea").length() == 1 &&
      plot_area.children.filter(node => node.name.has_suffix("Chart")) is [plot] &&
      plot.name == kind &&
      (!has_area_gradient || !plot.children_named("ser").any(series =>
        chart_path(Some(series), ["spPr", "grpFill"]) is Some(_),
      )) else {
      return None
    }
  }
  let plots : Array[ChartPlot] = []
  let warnings : Array[String] = []
  let mut nseries = 0
  let mut total_points = 0
  let mut scatter_x_requires_legacy = false
  let mut y_requires_legacy = false
  for node in plot_area.children {
    if !node.name.has_suffix("Chart") {
      continue
    }
    let kind = match node.name {
      "barChart" | "bar3DChart" => "bar"
      "lineChart" | "line3DChart" | "stockChart" => "line"
      "areaChart" | "area3DChart" => "area"
      "pieChart" | "pie3DChart" | "ofPieChart" => "pie"
      "doughnutChart" => "doughnut"
      "scatterChart" => "scatter"
      "radarChart" | "bubbleChart" | "surfaceChart" | "surface3DChart" => {
        let kind = node.name.unsafe_substring(start=0, end=node.name.length() - 5)
        let warning = kind + " charts are not supported"
        if !warnings.contains(warning) {
          warnings.push(warning)
        }
        continue
      }
      _ => continue
    }
    if plots.length() >= 16 {
      raise DrawingmlInvalid("chart plot limit")
    }
    let grouping = chart_attr(
      node.child("grouping"),
      "val",
      if kind == "line" {
        "standard"
      } else {
        "clustered"
      },
    )
    let series : Array[ChartSeries] = []
    for sn in node.children_named("ser") {
      if nseries >= 256 {
        raise DrawingmlInvalid("chart series limit")
      }
      let idx = chart_int(sn.child("idx"), "val", nseries)
      nseries += 1
      let scatter = kind == "scatter"
      let x_node = sn.child("xVal")
      let cats = chart_strings(if scatter { x_node } else { sn.child("cat") })
      let (vals, format, y_out_of_range) = chart_cached_numbers(
        sn.child(if scatter { "yVal" } else { "val" }),
        fallback_y~,
      )
      let (x_values, _, outside_shared_range) = if scatter {
        chart_cached_numbers(x_node, scatter_x=true)
      } else {
        ([], "", false)
      }
      scatter_x_requires_legacy = scatter_x_requires_legacy ||
        outside_shared_range
      y_requires_legacy = y_requires_legacy || y_out_of_range
      let point_count = cats.length() + vals.length() + x_values.length()
      if point_count > 1048576 - total_points {
        raise DrawingmlInvalid("chart aggregate points limit")
      }
      total_points += point_count
      let xs = if x_values.any(x => !x.is_nan()) { x_values } else { [] }
      let d_pts : Map[Int32, ChartNode] = Map([])
      for pt in sn.children_named("dPt") {
        if pt.child("spPr") is Some(sp) {
          d_pts[chart_int(pt.child("idx"), "val", -1)] = sp
        }
      }
      series.push({
        idx,
        name: chart_strings(sn.child("tx")).join(" "),
        cats,
        vals,
        xs,
        format,
        sp_pr: sn.child("spPr"),
        d_pts,
        marker: sn.child("marker"),
        d_lbls: sn.child("dLbls"),
      })
    }
    plots.push({
      kind,
      horizontal: kind == "bar" &&
      chart_attr(node.child("barDir"), "val", "col") == "bar",
      grouping,
      vary: chart_attr(node.child("varyColors"), "val", "0") != "0",
      series,
      gap: chart_double(node.child("gapWidth"), "val", 150),
      overlap: chart_double(
        node.child("overlap"),
        "val",
        if grouping == "stacked" || grouping == "percentStacked" {
          100
        } else {
          0
        },
      ),
      hole: if kind == "doughnut" {
        chart_double(node.child("holeSize"), "val", 50) / 100
      } else {
        0
      },
      first_ang: chart_double(node.child("firstSliceAng"), "val", 0),
      d_lbls: node.child("dLbls"),
      markers: kind == "scatter" ||
      (kind == "line" && chart_attr(node.child("marker"), "val", "1") != "0"),
      node,
    })
  }
  // Finite scatter X values outside the shared range may use a legacy
  // renderer once all series have passed validation.
  // Bound the number of paint resources and their stops. Solid charts keep
  // their previous budget, and the series are validated before any fallback.
  // The newly shared area gradients and bar shadow lists still use the
  // format-specific paths for out-of-bounds values, after validation.
  if scatter_x_requires_legacy || y_requires_legacy ||
    (has_gradient && (has_bar_group_fill || total_points > 4096)) {
    return None
  }
  if plots.is_empty() && warnings.is_empty() {
    return None
  }
  // Go selects the numeric X axis from the first usable plot. A scatter
  // after a categorical plot would use an absent axis in the fixed renderer.
  if plots.get(0) is Some(first) &&
    first.kind != "scatter" && first.kind != "pie" && first.kind != "doughnut" &&
    plots.any(plot => plot.kind == "scatter") {
    return None
  }
  Some({
    root,
    chart,
    plot_area,
    plots,
    base: chart_path(Some(root), ["txPr", "p", "pPr", "defRPr"]),
    warnings,
  })
}

///|
pub fn ChartModel::title(self : ChartModel) -> String {
  if chart_attr(self.chart.child("autoTitleDeleted"), "val", "0") == "1" {
    return ""
  }
  let title = self.chart.child("title")
  if chart_path(title, ["tx", "rich"]) is Some(rich) {
    let lines : Array[String] = []
    for p in rich.children_named("p") {
      let text = StringBuilder()
      for r in p.children_named("r") {
        text.write_string(chart_content(r.child("t")))
      }
      let line = text.to_string().trim().to_owned()
      if line != "" {
        lines.push(line)
      }
    }
    return lines.join(" ")
  }
  if chart_path(title, ["tx", "strRef"]) is Some(_) {
    return chart_strings(chart_child(title, "tx")).join(" ").trim().to_owned()
  }
  if self.plots.length() == 1 && self.plots[0].series.length() == 1 {
    return self.plots[0].series[0].name.trim().to_owned()
  }
  ""
}

///|
fn chart_series_name(series : ChartSeries, index : Int32) -> String {
  let name = series.name.trim().to_owned()
  if name == "" {
    "Series " + (index + 1).to_string()
  } else {
    name
  }
}

///|
fn chart_value(number : Double) -> @parquet.Value {
  if number.is_nan() || number.is_inf() {
    @parquet.Null
  } else {
    @parquet.NumberValue(number)
  }
}

///|
pub fn ChartModel::table(self : ChartModel) -> @parquet.Table? {
  let series : Array[ChartSeries] = []
  for plot in self.plots {
    for se in plot.series {
      if !se.vals.is_empty() {
        series.push(se)
      }
    }
  }
  if series.is_empty() {
    return None
  }
  let first = series[0]
  let scatter = self.plots.any(plot => plot.kind == "scatter")
  let mut wide = !scatter && first.cats.length() >= first.vals.length()
  for se in series {
    if se.vals.length() != first.vals.length() ||
      se.cats.length() < se.vals.length() {
      wide = false
    }
    if wide {
      for i in 0..<se.vals.length() {
        if se.cats[i] != first.cats[i] {
          wide = false
          break
        }
      }
    }
  }
  let columns : Array[@parquet.Column] = []
  let rows : Array[Array[@parquet.Value]] = []
  if wide {
    columns.push({ name: "Category", kind: @parquet.StringColumn, })
    let names : Map[String, Bool] = { "Category": true }
    for i, se in series {
      let base = chart_series_name(se, i)
      let mut name = base
      let mut suffix = 2
      while names.contains(name) {
        name = base + " (" + suffix.to_string() + ")"
        suffix += 1
      }
      names[name] = true
      columns.push({ name, kind: @parquet.NumberColumn, })
    }
    for i in 0..<first.vals.length() {
      let row : Array[@parquet.Value] = [@parquet.StringValue(first.cats[i])]
      for se in series {
        row.push(chart_value(se.vals[i]))
      }
      rows.push(row)
    }
  } else {
    columns.push({ name: "Series", kind: @parquet.StringColumn, })
    if scatter {
      columns.push({ name: "X", kind: @parquet.NumberColumn, })
      columns.push({ name: "Y", kind: @parquet.NumberColumn, })
    } else {
      columns.push({ name: "Category", kind: @parquet.StringColumn, })
      columns.push({ name: "Value", kind: @parquet.NumberColumn, })
    }
    for i, se in series {
      for j, value in se.vals {
        let key = if scatter {
          match se.xs.get(j) {
            Some(x) => chart_value(x)
            None => @parquet.Null
          }
        } else {
          @parquet.StringValue(se.cats.get(j).unwrap_or((j + 1).to_string()))
        }
        rows.push([
          @parquet.StringValue(chart_series_name(se, i)),
          key,
          chart_value(value),
        ])
      }
    }
  }
  Some({ columns, rows, })
}

///|
pub fn ChartModel::describe(
  self : ChartModel,
  include_data : Bool,
) -> String {
  let kind = match self.plots.get(0) {
    Some({ kind: "bar", horizontal: true, .. }) => "Bar chart"
    Some({ kind: "bar", .. }) => "Column chart"
    Some({ kind: "line", .. }) => "Line chart"
    Some({ kind: "area", .. }) => "Area chart"
    Some({ kind: "pie", .. }) => "Pie chart"
    Some({ kind: "doughnut", .. }) => "Doughnut chart"
    Some({ kind: "scatter", .. }) => "Scatter chart"
    _ => "Chart"
  }
  let out = StringBuilder()
  out.write_string(kind)
  let title = self.title()
  if title != "" {
    out.write_string(": " + title)
  }
  if !include_data {
    return out.to_string()
  }
  let mut count = 0
  for plot in self.plots {
    for se in plot.series {
      if count >= 8 || out.to_string().length() > 1200 {
        out.write_string("; …")
        return out.to_string()
      }
      out.write_string("; " + chart_series_name(se, count) + ": ")
      count += 1
      for i, value in se.vals {
        if i >= 24 {
          out.write_string(", …")
          break
        }
        if i > 0 {
          out.write_string(", ")
        }
        let text = if value.is_nan() { "–" } else { chart_render_number(value, se.format) }
        if plot.kind == "scatter" && se.xs.get(i) is Some(x) {
          out.write_string("(" + chart_render_number(x, "") + ", " + text + ")")
        } else {
          let cat = se.cats.get(i).unwrap_or("").trim().to_owned()
          if cat != "" {
            out.write_string(cat + " ")
          }
          out.write_string(text)
        }
      }
    }
  }
  out.to_string()
}

///|
pub fn store_chart_table(
  writer : @core.DocumentWriter,
  table : @parquet.Table,
  id : String,
  title : String,
  view : String,
  page : Int32,
) -> Unit raise {
  let part = writer.add_part("table", @parquet.encode(table))
  let metadata : Map[String, Json] = {
    "id": Json::string(id),
    "part": Json::string(part),
    "rows": Json::number(table.rows.length().to_double()),
    "columns": Json::array(
      table.columns.map(column => {
        Json::object({
          "name": Json::string(column.name),
          "type": Json::string(
            if column.kind == @parquet.StringColumn {
              "string"
            } else {
              "number"
            },
          ),
        })
      }),
    ),
  }
  if title != "" {
    metadata["title"] = Json::string(title)
  }
  if view != "" {
    metadata["view"] = Json::string(view)
  }
  if page > 0 {
    metadata["page"] = Json::number(page.to_double())
  }
  writer.add_table(Json::object(metadata))
}

///|
// Deliberately narrow, lossless rich-title subset; richer layout remains legacy.
fn chart_simple_rich(node : ChartNode) -> Bool {
  if node.children_named("p").length() != 1 {
    return false
  }
  let p = node.child("p").unwrap()
  if p.children_named("r").length() != 1 {
    return false
  }
  let r = p.child("r").unwrap()
  if r.children_named("t").length() != 1 {
    return false
  }
  let pending = [node]
  while !pending.is_empty() {
    let n = pending.pop().unwrap()
    if !n.attrs.is_empty() {
      return false
    }
    match n.name {
      "rich" =>
        for c in n.children {
          if !["bodyPr", "lstStyle", "p"].contains(c.name) {
            return false
          }
        }
      "p" =>
        for c in n.children {
          if !["pPr", "r", "endParaRPr"].contains(c.name) {
            return false
          }
        }
      "pPr" =>
        for c in n.children {
          if c.name != "defRPr" {
            return false
          }
        }
      "r" =>
        for c in n.children {
          if !["rPr", "t"].contains(c.name) {
            return false
          }
        }
      "t" =>
        if n.text != n.text.trim().to_owned() ||
          !n.children.is_empty() ||
          n.text.contains("\n") ||
          n.text.contains("\r") ||
          n.text.contains("\t") {
          return false
        }
      "bodyPr" | "lstStyle" | "defRPr" | "rPr" | "endParaRPr" =>
        if !n.children.is_empty() {
          return false
        }
      _ => return false
    }
    for child in n.children {
      pending.push(child)
    }
  }
  true
}

///|
// Fixed Go draws a standard pie without exploding its slices. The
// format-specific renderers agree when the first series explicitly uses 0.
fn chart_zero_pie_explosions(root : ChartNode) -> Int32 {
  guard root.name == "chartSpace" &&
    root.children_named("chart") is [chart] &&
    chart.children_named("plotArea") is [area] &&
    area.children.filter(child => child.name.has_suffix("Chart")) is [plot] &&
    plot.name == "pieChart" &&
    plot.children_named("ser").get(0) is Some(series) else {
    return 0
  }
  let points = series.children_named("dPt")
  if !points.any(point => point.child("explosion") is Some(_)) {
    return 0
  }
  let angles = plot.children_named("firstSliceAng")
  if angles.length() > 1 {
    return 0
  }
  if angles.get(0) is Some(angle) {
    if angle.attrs.length() != 1 ||
      !angle.children.is_empty() ||
      !angle.text.is_empty() {
      return 0
    }
    let degrees = @string.parse_double(angle.attr("val")) catch {
      _ => return 0
    }
    if !(degrees >= 0 && degrees <= 360) {
      return 0
    }
  }
  let indices : Map[Int32, Bool] = Map([])
  let zero_points : Map[Int32, Bool] = Map([])
  for point in points {
    guard point.children_named("idx") is [index_node] else { return 0 }
    let index = chart_int(Some(index_node), "val", -1)
    if index < 0 || index >= 1048576 || indices.contains(index) {
      return 0
    }
    indices[index] = true
    let explosions = point.children_named("explosion")
    if explosions.is_empty() {
      continue
    }
    guard explosions is [explosion] &&
      explosion.attrs.length() == 1 &&
      explosion.attr("val") == "0" &&
      explosion.text.is_empty() &&
      explosion.children.is_empty() else {
      return 0
    }
    zero_points[index] = true
  }
  let value = series.child("val")
  let cache = match chart_child(value, "numRef") {
    Some(reference) => reference.child("numCache")
    None => chart_child(value, "numLit")
  }
  guard cache is Some(cache) else { return 0 }
  let matched : Map[Int32, Bool] = Map([])
  for pt in cache.children_named("pt") {
    let index = chart_int(Some(pt), "idx", -1)
    if zero_points.contains(index) {
      let number = @string.parse_double(
        chart_content(pt.child("v")).trim().to_owned(),
      ) catch {
        _ => return 0
      }
      if matched.contains(index) ||
        number.is_nan() ||
        number <= 0 ||
        number > 1000000000000.0 {
        return 0
      }
      matched[index] = true
    }
  }
  if matched.length() == zero_points.length() {
    matched.length()
  } else {
    0
  }
}

///|
// Features the existing format-specific renderers already implement but the
// bounded shared subset does not. Callers retain their legacy implementation.
pub fn chart_needs_legacy(
  root : ChartNode,
  axis_titles~ : Bool = true,
  leader_lines~ : Bool = true,
  data_tables~ : Bool = true,
) -> Bool {
  let pending = [root]
  let mut has_leader_flag = false
  let mut has_leader_style = false
  let mut allowed_explosions = None
  while !pending.is_empty() {
    let n = pending.pop().unwrap()
    if n.name == "explosion" {
      // The walk includes every structurally validated pie point. An
      // extra explosion anywhere else still forces the legacy route.
      let remaining = match allowed_explosions {
        Some(count) => count
        None => chart_zero_pie_explosions(root)
      }
      if remaining <= 0 {
        return true
      }
      allowed_explosions = Some(remaining - 1)
    }
    if ["separator", "dLblPos"].contains(n.name) ||
      (data_tables && n.name == "dTable") ||
      (
        axis_titles &&
        ["catAx", "valAx", "dateAx", "serAx"].contains(n.name) &&
        n.child("title") is Some(_)
      ) ||
      (n.name == "dLbl" && n.child("tx") is Some(_)) {
      return true
    }
    if n.name == "showLeaderLines" {
      has_leader_flag = true
    }
    if n.name == "leaderLines" {
      has_leader_style = true
    }
    for child in n.children {
      pending.push(child)
    }
  }
  has_leader_flag && (leader_lines || has_leader_style)
}

///|
fn chart_has_nonempty_effect_list(style : ChartNode?) -> Bool {
  chart_child(style, "effectLst") is Some(list) && !list.children.is_empty()
}

///|
fn ChartModel::has_bar_series_shadow(
  self : ChartModel,
  list_only~ : Bool = false,
) -> Bool {
  self.plots.any(plot => {
    plot.series.any(series => {
      chart_has_nonempty_effect_list(series.sp_pr) ||
      (!list_only && chart_child(series.sp_pr, "effectDag") is Some(_))
    })
  })
}

///|
fn ChartModel::has_area_series_gradient(self : ChartModel) -> Bool {
  self.plots.length() == 1 &&
  self.plots[0].node.name == "areaChart" &&
  self.plots[0].series.any(series => {
    chart_child(series.sp_pr, "gradFill") is Some(_)
  })
}

///|
// Keep the existing routes if omitting their decorations would otherwise
// replace visible output with a chart whose shared plot cannot draw data.
pub fn ChartModel::has_drawable_plot(self : ChartModel) -> Bool {
  guard self.plots.get(0) is Some(first) else { return false }
  if first.kind == "pie" || first.kind == "doughnut" {
    return match first.series.get(0) {
      Some(series) => series.vals.any(value => value > 0.0)
      None => false
    }
  }
  self.plots.any(plot => {
    ["bar", "line", "area", "scatter"].contains(plot.kind) &&
    plot.series.any(series => series.vals.any(value => !value.is_nan()))
  })
}
