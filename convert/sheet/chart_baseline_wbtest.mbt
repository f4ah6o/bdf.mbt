///|
// Fixed from the unchanged paint_picture at base 287ae8b5. Independently executed
// old/new implementations produced byte-identical documents and tile objects
// for all six cases before these expectations were recorded.
test "sheet original default picture output stays byte exact" {
  let base = chart_object_picture()
  let pictures = [
    base,
    { ..base, rotation: 5400000, },
    { ..base, flip_horizontal: true, flip_vertical: true, },
    { ..base, alpha: Some(0.5F), description: "figure", },
    { ..base, frame_width: 80, frame_height: 60, },
    { ..base, crop_left: 0.25, crop_top: 0.25, crop_right: 0.1, },
  ]
  let expected = [
    (
      "f94b0b86762196d0422e49add4bb352c0578d3f9028b57c82f21e86a54388134", "03dba8752fccf288d6f1a91e83c7c70972a10a3c1367bf5335377757693a5189",
    ),
    (
      "109799ae12411cb348b4428f0251d2e00ec9e6dde632d532aae0a7988b577678", "ed55feff351be24c17f015f58e58e0ede5e4f795507479cb7221992a3068dda7",
    ),
    (
      "f65af0807af60f942f2fd21148b270fd34458e64b3798c66037b1e886f6b9f97", "dc6a424533ed5d58ec0d6c7c732be94274173bed6495d3b8a5f731bce3a2fb1c",
    ),
    (
      "a33bf7cbe2099e0c4dc96205a6efe722fc28f7a9a0da8566fbb1bbdb6e65744e", "ac39297a3e9909966eb48517eef5262a2bfa658775528538f48477821ee6b25d",
    ),
    (
      "f94b0b86762196d0422e49add4bb352c0578d3f9028b57c82f21e86a54388134", "03dba8752fccf288d6f1a91e83c7c70972a10a3c1367bf5335377757693a5189",
    ),
    (
      "fceb9a674ac36b663c38e80985af7f37549924213009b967ed314290446a27a1", "9eaa8c3188575202e1256ad64744e1a1458b16d069c8600102ef4088d2bf03d1",
    ),
  ]
  for i, picture in pictures {
    let context = chart_object_context()
    let writer = @core.DocumentWriter::new()
    ignore(
      context.paint_picture(writer, picture, [0, 80], [0, 100], 100, None, 100),
    )
    assert_eq(@core.sha256_hex(writer.write_single()), expected[i].0)
    assert_eq(context.tiles.length(), 1)
    assert_eq(@core.sha256_hex(context.tiles[0].object.encode()), expected[i].1)
  }
}
