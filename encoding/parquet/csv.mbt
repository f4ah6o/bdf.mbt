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
  out.write_bytes(data)
}

///|
fn csv_write_field(
  out : @buffer.Buffer,
  field : String,
  limit : Int32,
) -> Unit raise {
  let space = match field.iter().next() {
    Some(first) => csv_space(first)
    None => false
  }
  if field == "\\." ||
    space ||
    field.contains(",") ||
    field.contains("\"") ||
    field.contains("\r") ||
    field.contains("\n") {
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
      timestamp + fraction.trim_end(chars="0").to_string() + "Z"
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
  let out = @buffer.new()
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
