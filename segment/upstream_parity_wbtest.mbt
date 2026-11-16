///|
fn segment_upstream_bytes(text : String) -> Bytes raise {
  @base64.decode(text[:])
}

///|
test "segment writer matches upstream page outline and stored dependencies" {
  let input = segment_upstream_bytes(SEGMENT_UPSTREAM_INPUT)
  let selection : @core.Segment = { view: "pages", from: 3, to: 6, }
  let cases : Array[(Array[@core.Segment], String)] = [
    ([], SEGMENT_UPSTREAM_FULL),
    ([{ view: "pages", from: 0, to: 3, }], SEGMENT_UPSTREAM_HAVE),
  ]
  for (have, fixture) in cases {
    let actual = write_unsealed(input, selection, have~)
    let upstream = segment_upstream_bytes(fixture)
    let a = @core.open_single(actual)
    let b = @core.open_single(upstream)
    assert_eq(
      @core.parse_segment(@core.manifest_json(actual).stringify()),
      Some(selection),
    )
    assert_eq(a.manifest.views.length(), b.manifest.views.length())
    for i, view in a.manifest.views {
      assert_eq(view.id, b.manifest.views[i].id)
      assert_eq(view.kind, b.manifest.views[i].kind)
      assert_eq(view.pages.length(), b.manifest.views[i].pages.length())
      assert_true(view.text_index is None)
      for j, page in view.pages {
        assert_eq(page.width, b.manifest.views[i].pages[j].width)
        assert_eq(page.height, b.manifest.views[i].pages[j].height)
        assert_eq(
          page.layers.length(),
          b.manifest.views[i].pages[j].layers.length(),
        )
        for k, layer in page.layers {
          assert_eq(layer.object, b.manifest.views[i].pages[j].layers[k].object)
          assert_eq(layer.role, b.manifest.views[i].pages[j].layers[k].role)
        }
      }
    }
    let a_parts = @core.single_to_split(actual).parts
    let b_parts = @core.single_to_split(upstream).parts
    assert_eq(a_parts.length(), b_parts.length())
    for i, part in a_parts {
      assert_eq(part.hash, b_parts[i].hash)
      assert_eq(part.data, b_parts[i].data)
    }
  }
}
