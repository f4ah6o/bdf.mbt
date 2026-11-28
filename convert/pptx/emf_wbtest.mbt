///|
test "PPTX pictures stored as EMF are replayed" {
  let data = @gzip.decompress(
    @base64.decode(pptx_emf_fixture[:], ignore_whitespace=true)[:],
  )
  let result = convert(data)
  assert_eq(result.pages, 1)
  let doc = @core.open_single(result.bdf)
  let mut found = false
  for page in doc.manifest.views[0].pages {
    for layer in page.layers {
      let object = @core.decode_object(doc.part(layer.object))
      if object.strings.contains("EMF テキスト") {
        found = true
        assert_eq(object.images.length(), 1)
      }
    }
  }
  assert_eq(found, true)
}

///|
test "PPTX EMF shared by slide background and picture still replays picture" {
  let fixture = @gzip.decompress(
    @base64.decode(pptx_emf_fixture[:], ignore_whitespace=true)[:],
  )
  let emf_bytes = @ooxml.open_ooxml(fixture).read("ppt/media/image1.emf")
  let rel = "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/image\" Target=\"../media/image1.emf\"/></Relationships>"
  let slide = "<p:sld xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\"><p:cSld><p:bg><p:bgPr><a:blipFill><a:blip r:embed=\"rId1\"/><a:stretch><a:fillRect/></a:stretch></a:blipFill></p:bgPr></p:bg><p:spTree><p:nvGrpSpPr><p:cNvPr id=\"1\" name=\"\"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/><p:pic><p:nvPicPr><p:cNvPr id=\"2\" name=\"Picture 1\"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr><p:blipFill><a:blip r:embed=\"rId1\"/><a:stretch><a:fillRect/></a:stretch></p:blipFill><p:spPr><a:xfrm><a:off x=\"914400\" y=\"914400\"/><a:ext cx=\"3810000\" cy=\"3810000\"/></a:xfrm><a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom></p:spPr></p:pic></p:spTree></p:cSld></p:sld>"
  let data = pptx_test_zip_bytes([
    ("_rels/.rels", @utf8.encode(pptx_test_root_rels)),
    ("ppt/presentation.xml", @utf8.encode(pptx_test_presentation)),
    (
      "ppt/_rels/presentation.xml.rels",
      @utf8.encode(pptx_test_presentation_rels),
    ),
    ("ppt/slides/slide1.xml", @utf8.encode(slide)),
    ("ppt/slides/_rels/slide1.xml.rels", @utf8.encode(rel)),
    ("ppt/media/image1.emf", emf_bytes),
  ])
  let result = convert(data)
  assert_eq(result.pages, 1)
  let doc = @core.open_single(result.bdf)
  let body = @core.decode_object(doc.part(pptx_body_layer(doc.manifest).object))
  assert_true(body.strings.contains("EMF テキスト"))
  assert_eq(body.images.length(), 1)
}

///|
test "PPTX image cache deduplicates metafiles by content hash and caps retained bytes" {
  let cache = pptx_new_image_cache(max_metafile_bytes=16)
  let payload_a = b"0123456789" // 10 bytes
  let hash_a = @core.hash_of(payload_a)
  cache.put_metafile(hash_a, payload_a)
  cache.put_metafile(hash_a, payload_a)
  assert_eq(cache.metafile_total_bytes, 10)
  assert_eq(cache.metafile_bytes.length(), 1)
  let payload_b = b"abcdefghij" // 10 bytes (would exceed 16)
  let hash_b = @core.hash_of(payload_b)
  cache.put_metafile(hash_b, payload_b)
  assert_eq(cache.metafile_total_bytes, 10)
  assert_true(!cache.metafile_bytes.contains(hash_b))
  let payload_c = b"123456" // 6 bytes
  let hash_c = @core.hash_of(payload_c)
  cache.put_metafile(hash_c, payload_c)
  assert_eq(cache.metafile_total_bytes, 16)
  assert_true(cache.metafile_bytes.contains(hash_c))
}
