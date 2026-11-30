///|
test "shape text uses the frame insets, vertical anchor, and script fonts" {
  let frame : GridShapeTextFrame = {
    insets: (2.0, 1.0, 4.0, 3.0),
    anchor: "b",
    wrap: false,
    paragraphs: [
      {
        align: "r",
        runs: [
          {
            style: {
              text: "A日",
              size: 10.0,
              bold: false,
              italic: false,
              color: 0x000000ffU,
            },
            latin: "Arial",
            east_asian: "MS Mincho",
            language: "ja-JP",
          },
        ],
      },
    ],
  }
  let builder = @core.ObjectBuilder::new()
  paint_shape_text_frame(builder, frame, 60.0, 24.0, leading_space=0.0)
  let resources = @core.decode_object_resources(builder.encode())
  assert_eq(resources.fonts.map(font => font.family), [
    @fontdb.css_family("Arial"),
    @fontdb.css_family("MS Mincho"),
  ])
  let text = @render.compile_object(resources.object).filter_map(command => {
    if command is FillText(text, x, y, advance) {
      Some((text, x, y, advance))
    } else {
      None
    }
  })
  assert_eq(text, [("A", 40.5, 18.5, 5.5), ("日", 46.0, 18.5, 10.0)])
  let wrapped = @core.ObjectBuilder::new()
  paint_shape_text_frame(
    wrapped,
    { ..frame, anchor: "t", wrap: true, },
    19.0,
    30.0,
    leading_space=0.0,
  )
  let commands = @render.compile_object(@core.decode_object(wrapped.encode()))
  assert_true(commands.any(command => command is FillText("A", 9.5, 10.0, 5.5)))
  assert_true(
    commands.any(command => command is FillText("日", 5.0, 21.5, 10.0)),
  )

  let clipped = @core.ObjectBuilder::new()
  paint_shape_text_frame(
    clipped,
    { ..frame, anchor: "t", },
    8.0,
    14.0,
    leading_space=0.0,
    clip_vertical=true,
  )
  assert_eq(
    @render.compile_object(@core.decode_object(clipped.encode())).filter(command => {
      match command {
        Save | ClipRect(_, _, _, _) | FillText(_, _, _, _) | Restore => true
        _ => false
      }
    }).map(command => match command {
      Save => "save"
      ClipRect(x, 1.0, width, 10.0) if x < -13.5 && x + width > 8.0 => "clip"
      FillText("A", _, 10.0, _) => "latin"
      FillText("日", _, 10.0, _) => "cjk"
      Restore => "restore"
      _ => "unexpected"
    }),
    ["save", "clip", "latin", "cjk", "restore"],
  )
}
