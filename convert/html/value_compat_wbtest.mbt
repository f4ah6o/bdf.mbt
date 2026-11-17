///|
test "shared reference decoding retains converter BDF bytes" {
  let cases = [
    "<p>plain 日本</p>",
    "<title>&NotEqualTilde;</title><p>&copy=1 &amp;copy; &#13;</p>",
    "<p>a\r\nb\rc\n</p><pre>a\r\nb\rc\n</pre>",
    "<p>a\u{0}b &am\u{0}p;</p>",
    "<img alt='&copyx &copy; &amp;copy; &#x80;'>",
    "<p>before<script>&amp;\r\n</script>after</p>",
    "<p>&#0;&#xD800;&#x110000; &unknown;</p>",
  ]
  let hashes : Array[String] = []
  for html in cases {
    hashes.push(@core.sha256_hex(convert(@utf8.encode(html), extract="none").bdf))
  }
  assert_eq(hashes, ["1f3c484f24f138d6b56714e3c5c5015fad5df8933ec6e63fd373817138a32da1", "06724bb7f0b9b031008a5ece32964981f99413e4912ba5a3f0297d2aa1e6a215", "4cfa6ec0a79bc07dfd23b688f6f1e8de315d62a48a2bcb976e603d58a1d5ba70", "64b1ca2d2dd0e8870b17c2a2a8e7b806bf06bb67a3e2d9581ec1189a58443719", "b664604309ab8a3e78ac0f0adedcf9de1fbea24e6c6026369417da253bdfc976", "313e2a3c9bd1863e27d42d53c92b868348bd90a055926126b5120e1aaa8d0147", "c77779f181cd0a6c24493afdbe899154b029133c3bbe25c88946f27c9efa4d01"])
}
