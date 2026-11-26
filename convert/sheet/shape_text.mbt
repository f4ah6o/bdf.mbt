///|
fn shape_text_family(run : GridShapeFontRun, east_asian : Bool) -> String {
  if run.east_asian != "" && east_asian {
    run.east_asian
  } else if run.latin != "" {
    run.latin
  } else {
    "Calibri"
  }
}

///|
fn paint_shape_text_frame(
  object : @core.ObjectBuilder,
  frame : GridShapeTextFrame,
  width : Double,
  height : Double,
  leading_space~ : Double,
) -> Unit raise {
  let (left, top, right, bottom) = frame.insets
  let left = left.max(leading_space)
  let available = (width - left - right).max(0.0)
  let paragraphs = frame.paragraphs.map(paragraph => {
    let measures : Array[RichMeasureRun] = paragraph.runs.map(run => {
      text: run.style.text,
      size: run.style.size,
      vertical: "",
    })
    let items = rich_wrap_items(measures, (index, char, size) => {
      sized_fallback_advance(char, paragraph.runs[index].style.bold, size)
    })
    let ranges : Array[(Int32, Int32)] = []
    let lines = rich_wrap_lines(
      items,
      if frame.wrap {
        available
      } else {
        1.0e300
      },
      18.0,
      Some(ranges),
    )
    (paragraph, items, lines, ranges)
  })
  let mut total_height = 0.0
  for (_, _, lines, _) in paragraphs {
    for line in lines {
      total_height += line.size * 1.15
    }
  }
  let extra = height - top - bottom - total_height
  let mut y = top +
    (match frame.anchor {
      "ctr" => extra / 2.0
      "b" => extra
      _ => 0.0
    })
  object.mark(3, "")
  let mut language = ""
  for index, (paragraph, items, lines, ranges) in paragraphs {
    if index > 0 {
      object.mark(0, "")
    }
    for i, line in lines {
      if i > 0 {
        object.mark(if line.cjk_wrap { 5 } else { 1 }, "")
      }
      let mut x = left +
        (match paragraph.align {
          "r" => available - line.width
          "ctr" => (available - line.width) / 2.0
          _ => 0.0
        })
      let baseline = y + 0.9 * line.size
      y += 1.15 * line.size
      let (start, last) = ranges[i]
      let mut end = last
      while end > start && break_space(items[end - 1].character) {
        end -= 1
      }
      let mut j = start
      while j < end {
        let first = items[j]
        let run = paragraph.runs[first.run]
        let east_asian = is_cjk(first.character.to_int())
        let family = shape_text_family(run, east_asian)
        let text = StringBuilder()
        let mut advance = 0.0
        while j < end &&
              items[j].run == first.run &&
              is_cjk(items[j].character.to_int()) == east_asian {
          text.write_char(items[j].character)
          advance += items[j].width
          j += 1
        }
        if run.language != language {
          object.mark(12, run.language)
          language = run.language
        }
        let font = object.add_font({
          hash: None,
          family: @fontdb.css_family(family),
          weight: if run.style.bold {
            700
          } else {
            400
          },
          style: if run.style.italic {
            1
          } else {
            0
          },
        })
        object.font(font, Float::from_double(run.style.size))
        object.fill_color(run.style.color)
        object.fill_text(
          text.to_string(),
          Float::from_double(x),
          Float::from_double(baseline),
          Float::from_double(advance),
        )
        x += advance
      }
    }
  }
}
