///|
fn csv_space(ch : Char) -> Bool {
  let c = ch.to_int()
  (c >= 9 && c <= 13) ||
  c == 32 ||
  c == 0x85 ||
  c == 0xa0 ||
  c == 0x1680 ||
  (c >= 0x2000 && c <= 0x200a) ||
  c == 0x2028 ||
  c == 0x2029 ||
  c == 0x202f ||
  c == 0x205f ||
  c == 0x3000
}

///|
fn csv_write_bytes(
  out : @buffer.Buffer,
  data : Bytes,
  limit : Int32,
) -> Unit raise {
  if data.length() > limit - out.length() {
    raise InvalidTable("CSV output exceeds the byte limit")
  }
  out.write_bytesview(data)
}

///|
fn csv_field_quoted(field : String) -> Bool {
  let space = match field.iter().next() {
    Some(first) => csv_space(first)
    None => false
  }
  field == "\\." ||
  space ||
  field.contains(",") ||
  field.contains("\"") ||
  field.contains("\r") ||
  field.contains("\n")
}

///|
fn csv_write_field(
  out : @buffer.Buffer,
  field : String,
  limit : Int32,
) -> Unit raise {
  if csv_field_quoted(field) {
    csv_write_bytes(out, b"\"", limit)
    csv_write_bytes(
      out,
      @utf8.encode(field.replace_all(old="\"", new="\"\"")),
      limit,
    )
    csv_write_bytes(out, b"\"", limit)
  } else {
    csv_write_bytes(out, @utf8.encode(field), limit)
  }
}

///|
// Go's shortest general form switches to an exponent outside [-4, 5].
fn csv_number(value : Double) -> String {
  if value.is_nan() {
    return "NaN"
  }
  if value.is_inf() {
    return if value < 0.0 { "-Inf" } else { "+Inf" }
  }
  let sign = if value < 0.0 || (value == 0.0 && 1.0 / value < 0.0) {
    "-"
  } else {
    ""
  }
  if value == 0.0 {
    return sign + "0"
  }
  let text = value.abs().to_string().to_lower()
  let exp_pos = text.find("e").unwrap_or(text.length())
  let coefficient = text[:exp_pos].to_owned()
  let exponent = if exp_pos < text.length() {
    @string.parse_int(text[exp_pos + 1:].to_owned()) catch {
      _ => 0
    }
  } else {
    0
  }
  let dot = coefficient.find(".").unwrap_or(coefficient.length())
  let digits = coefficient.replace(old=".", new="")
  let mut start = 0
  while start < digits.length() && digits[start] == 48 {
    start += 1
  }
  let mut end = digits.length()
  while end > start + 1 && digits[end - 1] == 48 {
    end -= 1
  }
  let digits = digits[start:end].to_owned()
  let point = dot + exponent - start
  let exponent = point - 1
  if exponent < -4 || exponent >= 6 {
    let mantissa = if digits.length() == 1 {
      digits
    } else {
      digits[:1].to_owned() + "." + digits[1:].to_owned()
    }
    let exp_sign = if exponent < 0 { "-" } else { "+" }
    sign + mantissa + "e" + exp_sign + parquet_pad2(exponent.abs().to_int64())
  } else if point <= 0 {
    sign + "0." + "0".repeat(-point) + digits
  } else if point >= digits.length() {
    sign + digits + "0".repeat(point - digits.length())
  } else {
    sign + digits[:point].to_owned() + "." + digits[point:].to_owned()
  }
}

///|
/// Format a table value as text, preserving numbers and UTC dates.
pub fn Value::table_text(value : Value) -> String {
  match value {
    Null => ""
    StringValue(text) => text
    IntegerValue(number) => number.to_string()
    NumberValue(number) => csv_number(number)
    BooleanValue(value) => if value { "true" } else { "false" }
    DateValue(days) => parquet_date_text(days)
    DateTimeValue(millis) => {
      let seconds = parquet_floor_div(millis, 1000L)
      let days = parquet_floor_div(seconds, 86400L)
      let nanos = (millis - seconds * 1000L) * 1000000L
      let fraction = parquet_frac_text(nanos, parquet_frac_digits(nanos))
      let timestamp = parquet_date_text(days) +
        "T" +
        parquet_clock_text(seconds, 0L, 0)
      timestamp + fraction.trim_end(chars="0").to_owned() + "Z"
    }
  }
}

///|
/// Text presentation for bounded Parquet table exports.
pub(all) enum TablePresentation {
  Standard
  MarkdownUtc
}

///|
/// Decode a related table and write UTF-8 CSV with one header row.
/// The caller supplies the remaining attachment byte budget.
pub fn decode_csv(
  data : Bytes,
  max_bytes~ : Int32,
) -> (Bytes, Array[String]) raise {
  TablePresentation::Standard.decode_csv(data, max_bytes~)
}

///|
/// Decode a related table as CSV using the selected timestamp presentation.
pub fn TablePresentation::decode_csv(
  self : TablePresentation,
  data : Bytes,
  max_bytes~ : Int32,
) -> (Bytes, Array[String]) raise {
  if max_bytes <= 0 {
    raise InvalidTable("CSV output exceeds the byte limit")
  }
  if data.length() > 67108864 {
    raise InvalidTable("Parquet input exceeds 64 MiB")
  }
  let (table, warnings) = parquet_decode(data, csv=true, presentation=self)
  let out = Buffer()
  for index, column in table.columns {
    if index > 0 {
      csv_write_bytes(out, b",", max_bytes)
    }
    csv_write_field(out, column.name, max_bytes)
  }
  csv_write_bytes(out, b"\n", max_bytes)
  for row in table.rows {
    for index in 0..<table.columns.length() {
      if index > 0 {
        csv_write_bytes(out, b",", max_bytes)
      }
      csv_write_field(
        out,
        row.get(index).unwrap_or(Null).table_text(),
        max_bytes,
      )
    }
    csv_write_bytes(out, b"\n", max_bytes)
  }
  (out.to_bytes(), warnings)
}

///|
/// Read at most the first `rows` rows, with the same resource limits as CSV
/// export. The last required page is decoded once; later pages are skipped.
pub fn decode_table_prefix(
  data : Bytes,
  rows : Int32,
) -> (Table, Array[String]) raise {
  TablePresentation::Standard.decode_table_prefix(data, rows)
}

///|
/// Read a bounded preview using the same presentation as decode_csv.
pub fn TablePresentation::decode_table_prefix(
  self : TablePresentation,
  data : Bytes,
  rows : Int32,
) -> (Table, Array[String]) raise {
  if data.length() > 67108864 {
    raise InvalidTable("Parquet input exceeds 64 MiB")
  }
  parquet_decode(data, prefix_rows=Some(Int32::max(0, rows)), presentation=self)
}

///|
/// Extra raw values and an early lower bound used only by related Markdown CSV.
priv struct RelatedCsvBinary {
  fields : Map[(Int32, Int32), Bytes]
  mut remaining : Int64
}

///|
fn related_csv_hex_size(size : Int32) -> Int64 {
  // Widen an Int32 byte length before multiplication.
  2L + 2L * size.to_int64()
}

///|
fn RelatedCsvBinary::record(
  self : RelatedCsvBinary,
  row : Int32,
  column : Int32,
  data : Bytes,
  hex : Bool,
) -> Unit raise {
  let size = if hex {
    related_csv_hex_size(data.length())
  } else {
    data.length().to_int64()
  }
  if size > self.remaining {
    raise InvalidTable("CSV output exceeds the byte limit")
  }
  self.remaining -= size
  if hex {
    self.fields[(row, column)] = data
  }
}

///|
fn related_csv_write_hex(out : @buffer.Buffer, data : Bytes) -> Unit {
  let digits = b"0123456789abcdef"
  out.write_bytesview(b"0x")
  for byte in data {
    let i = byte.to_int()
    out.write_byte(digits[i >> 4])
    out.write_byte(digits[i & 0x0f])
  }
}

///|
fn related_csv_char_size(ch : Char) -> Int64 {
  let code = ch.to_int()
  if code < 0x80 {
    1L
  } else if code < 0x800 {
    2L
  } else if code < 0x10000 {
    3L
  } else {
    4L
  }
}

///|
/// Use the same field walk for measuring and emitting. The measuring pass
/// has no buffer and never constructs an escaped field or a hex string.
fn related_csv_field(field : String, out : @buffer.Buffer?) -> Int64 {
  let quoted = csv_field_quoted(field)
  let mut size = if quoted { 2L } else { 0L }
  if quoted && out is Some(buffer) {
    buffer.write_byte(b'"')
  }
  for ch in field {
    size += related_csv_char_size(ch)
    if quoted && ch == '"' {
      size += 1L
      if out is Some(buffer) {
        buffer.write_byte(b'"')
      }
    }
    if out is Some(buffer) {
      buffer.write_char_utf8(ch)
    }
  }
  if quoted && out is Some(buffer) {
    buffer.write_byte(b'"')
  }
  size
}

///|
fn related_csv_size_add(
  total : Int64,
  size : Int64,
  limit : Int64,
) -> Int64 raise {
  if size > limit - total {
    raise InvalidTable("CSV output exceeds the byte limit")
  }
  total + size
}

///|
fn related_csv_pass(
  table : Table,
  binary : RelatedCsvBinary,
  limit : Int64,
  out : @buffer.Buffer?,
) -> Int64 raise {
  let mut total = 0L
  let frame_size = Int32::max(1, table.columns.length()).to_int64()
  for index in -1..<table.rows.length() {
    total = related_csv_size_add(total, frame_size, limit)
    for column, header in table.columns {
      if column > 0 && out is Some(buffer) {
        buffer.write_byte(b',')
      }
      let size = match binary.fields.get((index, column)) {
        Some(data) => {
          if out is Some(buffer) {
            related_csv_write_hex(buffer, data)
          }
          related_csv_hex_size(data.length())
        }
        None => {
          let field = if index < 0 {
            header.name
          } else {
            table.rows[index][column].table_text()
          }
          related_csv_field(field, out)
        }
      }
      total = related_csv_size_add(total, size, limit)
    }
    if out is Some(buffer) {
      buffer.write_byte(b'\n')
    }
  }
  total
}

///|
/// Export a related Markdown DATA attachment, retaining eligible binary cells.
pub fn decode_related_markdown_csv(
  data : Bytes,
  max_bytes~ : Int32,
) -> (Bytes, Array[String]) raise {
  let limit = Int32::min(max_bytes, 67108864).to_int64()
  if limit <= 0L {
    raise InvalidTable("CSV output exceeds the byte limit")
  }
  if data.length() > 67108864 {
    raise InvalidTable("Parquet input exceeds 64 MiB")
  }
  let binary : RelatedCsvBinary = { fields: Map([]), remaining: limit, }
  let (table, warnings) = parquet_decode(
    data,
    csv=true,
    presentation=MarkdownUtc,
    binary_csv=Some(binary),
  )
  let measured = related_csv_pass(table, binary, limit, None)
  let out = @buffer.Buffer(capacity=measured.to_int())
  ignore(related_csv_pass(table, binary, measured, Some(out)))
  if out.length().to_int64() != measured {
    raise InvalidTable("CSV output size does not match its measurement")
  }
  (out.to_bytes(), warnings)
}
