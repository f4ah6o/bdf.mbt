///|
// Self-authored chart-only OOXML. Body object hashes are from the independent
// fixed Go a5e4d7a6 oracle, not from the implementation under test.
test "PPTX standard chart URI bar line pie match fixed Go body and tables" {
  let cases = [
    (
      "UEsDBBQAAAAIAAAAIVArDTHOkAAAAO4AAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbH2PQQ6CQAxFr0Jma6DEhQsDbNQbeIFmLMzEYaah1eDtHZCVMS7b/1//b3N9MUkxjyFKa5wqHwHEOhpRqsQUs9KnaUTN4zQAo73jQLCv6wPYFJWilrrcMF1zph4fQYvLnNfiU2xNxk1x+viWqNYgc/AWNcuwqPCTmyjIH/AZb1/tyq1ZlcnVI86z7LYEWN/s3lBLAwQUAAAACAAAACFQL5teKIoAAAD1AAAACwAAAF9yZWxzLy5yZWxzjc89DsIwDAXgq1Q5QF0YGFCSiaUr6gWi1PkRTWIlRoLbEzEVxMDo56fPsrziZjiW3EKkNjzSlpsSgZnOAM0GTKaNhTD3jSs1Ge5j9UDG3oxHOE7TCereEFruzWFelajzehDD8iT8xy7ORYuXYu8JM/848dXosqkeWQkiBqrYevhuj10WoCV8fKlfUEsDBBQAAAAIAAAAIVA2SaGViAAAAOkAAAAfAAAAcHB0L19yZWxzL3ByZXNlbnRhdGlvbi54bWwucmVsc43PPQoCMRAF4KssOcDOroWFJKlsthUvEJLJD+aPTAS9vUEsVrCwfPPgGx6/YFQ9lEw+VJoeKWYSzPdeTwCkPSZFc6mYR2NLS6qP2BxUpW/KIRyW5QhtbzDJ9+a0GcHaZlY2XZ8V/7GLtUHjueh7wtx/vACKweAAVXPYBXvHz3Wdh8ZAcvhaJl9QSwMEFAAAAAgAAAAhUCcQH6NIAQAAswQAABUAAABwcHQvY2hhcnRzL2NoYXJ0MS54bWztlEFOwzAQRa8S5QBMkwKLqo1UUokNC6RyAeMMaSTHtsaT0uMT126TUlAq1mzs8czP95O+nKVcyJ0g3lohMTm0SruFXKU7ZrsAcHKHrXB3xqLuZx+GWsH9kWqoSHw2um4V5LPZIxxN0mgg/mDQikanxTLi+EJ0bN4aVrhBhYxVshdqlWYp+KFVhteEwtfvgsrTR329aShIpVFBXJPpbH9XbKvOMRJWYeiQ/NZUhzCehbahCumiwwe/7ostUoMuyZbgT34NEymOBI7ppTlWlkvTaQ4m88jNSX+T9wxm68HF8liQRcHTb4I8CspLAQwEcGbqCfymuzaihSBKU2HxjBpJKK8edW/Ez6fw76fw51f4J0qI3HDO6HtU2VVU2Y9R5f9R7YtsCn8+hf9wc1QwfpRw+VoV1qiroXo1LnCT54ZBAOd/AYx/UsUXUEsDBBQAAAAIAAAAIVCf25gyowAAABABAAAUAAAAcHB0L3ByZXNlbnRhdGlvbi54bWyNj80KwjAQhF8l7AOYWNoqoe3JS8GbTxCS1AbyRzZC9emNWqTgxdssM/Mt00Uek0bts8gmeLI465HHHuacI6cU5aydwF2I2hdvCsmJXM50pdues7RirKVOGA8rJP0DCdNkpD4FeXOF9YEkbd9QnE1EGLrI0apRnTF/NTGqh6ppgST+kmlUe6BDR3+ylweRSw9tzdiRMSDy3kPdHMojtha2O4YnUEsDBBQAAAAIAAAAIVBaoZ7wigAAAOwAAAAgAAAAcHB0L3NsaWRlcy9fcmVscy9zbGlkZTEueG1sLnJlbHONz00KwjAQBeCrlBwg07pwIU1WbroVLzCkkx9sfkhG0Nsb0EUFFy7fPPiGN19oQw45NR9KGx5xS00Jz1xOAM14ithkLpR6Y3ONyD1WBwXNDR3BYRyPUPeG0PPeHJZVibqskxiuz0L/2NnaYOiczT1S4h8vwHis3EGsjlgJKd+XTzHJDgrQM3yN0y9QSwMEFAAAAAgAAAAhUBLly3gWAQAApQIAABUAAABwcHQvc2xpZGVzL3NsaWRlMS54bWydUsFuwyAM/RXEB8xdm6QTSnKqNu0yVep+ABFSkAJBhnbp34/QbE2kHqqesP3sp2c/Ssd815DBdNYzV1EVgmMAXihpuH/pnbQRa3s0PMQUj+BQemkDD7q3poP1alWA4drSiYQ/QtIg/9H2eG8eH5nv21YLuevFyUQtVxKUXRLllXae1qVj4tA14+vdN0o5RkfkTmnxjtyk3J4/ZpU9pqmv8x6Jbiq6psTGckUPFxuUDFpQmDqWY7EK98mGFk1dchYFk6GiWb6NWim5/IcwonIIREQ4z96KbMRFbNgU+ba4dsCNaNpgFu544OSE+om7C8UxxFMJlqLJAfE0E0E23g0/m9cke6FxnqeVlmbAzSf4sw7S76x/AVBLAQIUAxQAAAAIAAAAIVArDTHOkAAAAO4AAAATAAAAAAAAAAAAAACAAQAAAABbQ29udGVudF9UeXBlc10ueG1sUEsBAhQDFAAAAAgAAAAhUC+bXiiKAAAA9QAAAAsAAAAAAAAAAAAAAIABwQAAAF9yZWxzLy5yZWxzUEsBAhQDFAAAAAgAAAAhUDZJoZWIAAAA6QAAAB8AAAAAAAAAAAAAAIABdAEAAHBwdC9fcmVscy9wcmVzZW50YXRpb24ueG1sLnJlbHNQSwECFAMUAAAACAAAACFQJxAfo0gBAACzBAAAFQAAAAAAAAAAAAAAgAE5AgAAcHB0L2NoYXJ0cy9jaGFydDEueG1sUEsBAhQDFAAAAAgAAAAhUJ/bmDKjAAAAEAEAABQAAAAAAAAAAAAAAIABtAMAAHBwdC9wcmVzZW50YXRpb24ueG1sUEsBAhQDFAAAAAgAAAAhUFqhnvCKAAAA7AAAACAAAAAAAAAAAAAAAIABiQQAAHBwdC9zbGlkZXMvX3JlbHMvc2xpZGUxLnhtbC5yZWxzUEsBAhQDFAAAAAgAAAAhUBLly3gWAQAApQIAABUAAAAAAAAAAAAAAIABUQUAAHBwdC9zbGlkZXMvc2xpZGUxLnhtbFBLBQYAAAAABwAHAN0BAACaBgAAAAA=",
      "5201120b52a03ba4bad8450ce3b581fe", "8baa7d6ecfb3e6c71230f6aff40fc91f",
    ),
    (
      "UEsDBBQAAAAIAAAAIVArDTHOkAAAAO4AAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbH2PQQ6CQAxFr0Jma6DEhQsDbNQbeIFmLMzEYaah1eDtHZCVMS7b/1//b3N9MUkxjyFKa5wqHwHEOhpRqsQUs9KnaUTN4zQAo73jQLCv6wPYFJWilrrcMF1zph4fQYvLnNfiU2xNxk1x+viWqNYgc/AWNcuwqPCTmyjIH/AZb1/tyq1ZlcnVI86z7LYEWN/s3lBLAwQUAAAACAAAACFQL5teKIoAAAD1AAAACwAAAF9yZWxzLy5yZWxzjc89DsIwDAXgq1Q5QF0YGFCSiaUr6gWi1PkRTWIlRoLbEzEVxMDo56fPsrziZjiW3EKkNjzSlpsSgZnOAM0GTKaNhTD3jSs1Ge5j9UDG3oxHOE7TCereEFruzWFelajzehDD8iT8xy7ORYuXYu8JM/848dXosqkeWQkiBqrYevhuj10WoCV8fKlfUEsDBBQAAAAIAAAAIVA2SaGViAAAAOkAAAAfAAAAcHB0L19yZWxzL3ByZXNlbnRhdGlvbi54bWwucmVsc43PPQoCMRAF4KssOcDOroWFJKlsthUvEJLJD+aPTAS9vUEsVrCwfPPgGx6/YFQ9lEw+VJoeKWYSzPdeTwCkPSZFc6mYR2NLS6qP2BxUpW/KIRyW5QhtbzDJ9+a0GcHaZlY2XZ8V/7GLtUHjueh7wtx/vACKweAAVXPYBXvHz3Wdh8ZAcvhaJl9QSwMEFAAAAAgAAAAhUDJAOoBAAQAAnwQAABUAAABwcHQvY2hhcnRzL2NoYXJ0MS54bWztlM9OwzAMxl+l6gPgtQMO01ZpFIkLB6TxAlZjukhpEiXu2OPTLNm6P6AizlwSx/7y5ada7rJZNFt0vLHYULbvlPaLZpVvme0CwDdb6tDfGUt6qH0Y1yEPR9eCcPgpddspKGezRziY5MkA/2DQodR5tUw4IcCezbtkRc+kiElkO1SrvMghFK0yvHaEIVZSU3281TrT28E3qj2jFuhEvOTJhU2KfazOYto4Qe4iw/uw7qoNOUk+K5YQTmGNlQYPb3l2r/IQWa5NrzmazBMiZ8NLwTOarUcXy+eCIgmefhKUSVBfCmAkgBPTQBA23XcJLX7z2giqXkiTQxXUZ9lf4pdT+PdT+PMb/CMlJG449ei6VcVNq4pvW1X+t2pXFVP48yn8h1+3Ci7mD64mk1rSYozejI/gLoDDKIDT3MP5D6n6AlBLAwQUAAAACAAAACFQn9uYMqMAAAAQAQAAFAAAAHBwdC9wcmVzZW50YXRpb24ueG1sjY/NCsIwEIRfJewDmFjaKqHtyUvBm08QktQG8kc2QvXpjVqk4MXbLDPzLdNFHpNG7bPIJniyOOuRxx7mnCOnFOWsncBdiNoXbwrJiVzOdKXbnrO0YqylThgPKyT9AwnTZKQ+BXlzhfWBJG3fUJxNRBi6yNGqUZ0xfzUxqoeqaYEk/pJpVHugQ0d/spcHkUsPbc3YkTEg8t5D3RzKI7YWtjuGJ1BLAwQUAAAACAAAACFQWqGe8IoAAADsAAAAIAAAAHBwdC9zbGlkZXMvX3JlbHMvc2xpZGUxLnhtbC5yZWxzjc9NCsIwEAXgq5QcINO6cCFNVm66FS8wpJMfbH5IRtDbG9BFBRcu3zz4hjdfaEMOOTUfShsecUtNCc9cTgDNeIrYZC6UemNzjcg9VgcFzQ0dwWEcj1D3htDz3hyWVYm6rJMYrs9C/9jZ2mDonM09UuIfL8B4rNxBrI5YCSnfl08xyQ4K0DN8jdMvUEsDBBQAAAAIAAAAIVAS5ct4FgEAAKUCAAAVAAAAcHB0L3NsaWRlcy9zbGlkZTEueG1snVLBbsMgDP0VxAfMXZukE0pyqjbtMlXqfgARUpACQYZ26d+P0GxNpB6qnrD97KdnP0rHfNeQwXTWM1dRFYJjAF4oabh/6Z20EWt7NDzEFI/gUHppAw+6t6aD9WpVgOHa0omEP0LSIP/R9nhvHh+Z79tWC7nrxclELVcSlF0S5ZV2ntalY+LQNePr3TdKOUZH5E5p8Y7cpNyeP2aVPaapr/MeiW4quqbExnJFDxcblAxaUJg6lmOxCvfJhhZNXXIWBZOholm+jVopufyHMKJyCEREOM/eimzERWzYFPm2uHbAjWjaYBbueODkhPqJuwvFMcRTCZaiyQHxNBNBNt4NP5vXJHuhcZ6nlZZmwM0n+LMO0u+sfwFQSwECFAMUAAAACAAAACFQKw0xzpAAAADuAAAAEwAAAAAAAAAAAAAAgAEAAAAAW0NvbnRlbnRfVHlwZXNdLnhtbFBLAQIUAxQAAAAIAAAAIVAvm14oigAAAPUAAAALAAAAAAAAAAAAAACAAcEAAABfcmVscy8ucmVsc1BLAQIUAxQAAAAIAAAAIVA2SaGViAAAAOkAAAAfAAAAAAAAAAAAAACAAXQBAABwcHQvX3JlbHMvcHJlc2VudGF0aW9uLnhtbC5yZWxzUEsBAhQDFAAAAAgAAAAhUDJAOoBAAQAAnwQAABUAAAAAAAAAAAAAAIABOQIAAHBwdC9jaGFydHMvY2hhcnQxLnhtbFBLAQIUAxQAAAAIAAAAIVCf25gyowAAABABAAAUAAAAAAAAAAAAAACAAawDAABwcHQvcHJlc2VudGF0aW9uLnhtbFBLAQIUAxQAAAAIAAAAIVBaoZ7wigAAAOwAAAAgAAAAAAAAAAAAAACAAYEEAABwcHQvc2xpZGVzL19yZWxzL3NsaWRlMS54bWwucmVsc1BLAQIUAxQAAAAIAAAAIVAS5ct4FgEAAKUCAAAVAAAAAAAAAAAAAACAAUkFAABwcHQvc2xpZGVzL3NsaWRlMS54bWxQSwUGAAAAAAcABwDdAQAAkgYAAAAA",
      "883d7a18dc9392178e4f4d95b7134323", "8baa7d6ecfb3e6c71230f6aff40fc91f",
    ),
    (
      "UEsDBBQAAAAIAAAAIVArDTHOkAAAAO4AAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbH2PQQ6CQAxFr0Jma6DEhQsDbNQbeIFmLMzEYaah1eDtHZCVMS7b/1//b3N9MUkxjyFKa5wqHwHEOhpRqsQUs9KnaUTN4zQAo73jQLCv6wPYFJWilrrcMF1zph4fQYvLnNfiU2xNxk1x+viWqNYgc/AWNcuwqPCTmyjIH/AZb1/tyq1ZlcnVI86z7LYEWN/s3lBLAwQUAAAACAAAACFQL5teKIoAAAD1AAAACwAAAF9yZWxzLy5yZWxzjc89DsIwDAXgq1Q5QF0YGFCSiaUr6gWi1PkRTWIlRoLbEzEVxMDo56fPsrziZjiW3EKkNjzSlpsSgZnOAM0GTKaNhTD3jSs1Ge5j9UDG3oxHOE7TCereEFruzWFelajzehDD8iT8xy7ORYuXYu8JM/848dXosqkeWQkiBqrYevhuj10WoCV8fKlfUEsDBBQAAAAIAAAAIVA2SaGViAAAAOkAAAAfAAAAcHB0L19yZWxzL3ByZXNlbnRhdGlvbi54bWwucmVsc43PPQoCMRAF4KssOcDOroWFJKlsthUvEJLJD+aPTAS9vUEsVrCwfPPgGx6/YFQ9lEw+VJoeKWYSzPdeTwCkPSZFc6mYR2NLS6qP2BxUpW/KIRyW5QhtbzDJ9+a0GcHaZlY2XZ8V/7GLtUHjueh7wtx/vACKweAAVXPYBXvHz3Wdh8ZAcvhaJl9QSwMEFAAAAAgAAAAhUPcAJJ8fAQAA7QIAABUAAABwcHQvY2hhcnRzL2NoYXJ0MS54bWydkk1ugzAQha+COEAHkqoLRJASKnXTRaX0AiOYJpaMjcZDSm9fDE4AVVWqbuz5eX7+5HFeZdUZWY4tVhT1jTYuq3bxWaTNAFx1pgbdg23JDL0Pyw3KkPIJasZPZU6Nhk2SPMFoEgcD/IdBg8rERR5wfICd2Hclmp5Jk1AdXVDv4jQG32y1lT0TjrGi8nrogvxVWm3ZreSO2G+q7qdyMpUt18SrivSjS3EkVuSiNAef+XXqVDhe44Rf1Ri1UtrOyGSyDXASDTd5z8lsP7u0shSkQXD4TbAJgnItgJkAbkwDgd9M1wS06bVLW1PxQoYYtVcvqn/E39zDf7yHv/2Bf6WEwA1hRrAcJ6znrOlEpp6jNxuGzJ4bZgHcfhEsv3fxDVBLAwQUAAAACAAAACFQn9uYMqMAAAAQAQAAFAAAAHBwdC9wcmVzZW50YXRpb24ueG1sjY/NCsIwEIRfJewDmFjaKqHtyUvBm08QktQG8kc2QvXpjVqk4MXbLDPzLdNFHpNG7bPIJniyOOuRxx7mnCOnFOWsncBdiNoXbwrJiVzOdKXbnrO0YqylThgPKyT9AwnTZKQ+BXlzhfWBJG3fUJxNRBi6yNGqUZ0xfzUxqoeqaYEk/pJpVHugQ0d/spcHkUsPbc3YkTEg8t5D3RzKI7YWtjuGJ1BLAwQUAAAACAAAACFQWqGe8IoAAADsAAAAIAAAAHBwdC9zbGlkZXMvX3JlbHMvc2xpZGUxLnhtbC5yZWxzjc9NCsIwEAXgq5QcINO6cCFNVm66FS8wpJMfbH5IRtDbG9BFBRcu3zz4hjdfaEMOOTUfShsecUtNCc9cTgDNeIrYZC6UemNzjcg9VgcFzQ0dwWEcj1D3htDz3hyWVYm6rJMYrs9C/9jZ2mDonM09UuIfL8B4rNxBrI5YCSnfl08xyQ4K0DN8jdMvUEsDBBQAAAAIAAAAIVAS5ct4FgEAAKUCAAAVAAAAcHB0L3NsaWRlcy9zbGlkZTEueG1snVLBbsMgDP0VxAfMXZukE0pyqjbtMlXqfgARUpACQYZ26d+P0GxNpB6qnrD97KdnP0rHfNeQwXTWM1dRFYJjAF4oabh/6Z20EWt7NDzEFI/gUHppAw+6t6aD9WpVgOHa0omEP0LSIP/R9nhvHh+Z79tWC7nrxclELVcSlF0S5ZV2ntalY+LQNePr3TdKOUZH5E5p8Y7cpNyeP2aVPaapr/MeiW4quqbExnJFDxcblAxaUJg6lmOxCvfJhhZNXXIWBZOholm+jVopufyHMKJyCEREOM/eimzERWzYFPm2uHbAjWjaYBbueODkhPqJuwvFMcRTCZaiyQHxNBNBNt4NP5vXJHuhcZ6nlZZmwM0n+LMO0u+sfwFQSwECFAMUAAAACAAAACFQKw0xzpAAAADuAAAAEwAAAAAAAAAAAAAAgAEAAAAAW0NvbnRlbnRfVHlwZXNdLnhtbFBLAQIUAxQAAAAIAAAAIVAvm14oigAAAPUAAAALAAAAAAAAAAAAAACAAcEAAABfcmVscy8ucmVsc1BLAQIUAxQAAAAIAAAAIVA2SaGViAAAAOkAAAAfAAAAAAAAAAAAAACAAXQBAABwcHQvX3JlbHMvcHJlc2VudGF0aW9uLnhtbC5yZWxzUEsBAhQDFAAAAAgAAAAhUPcAJJ8fAQAA7QIAABUAAAAAAAAAAAAAAIABOQIAAHBwdC9jaGFydHMvY2hhcnQxLnhtbFBLAQIUAxQAAAAIAAAAIVCf25gyowAAABABAAAUAAAAAAAAAAAAAACAAYsDAABwcHQvcHJlc2VudGF0aW9uLnhtbFBLAQIUAxQAAAAIAAAAIVBaoZ7wigAAAOwAAAAgAAAAAAAAAAAAAACAAWAEAABwcHQvc2xpZGVzL19yZWxzL3NsaWRlMS54bWwucmVsc1BLAQIUAxQAAAAIAAAAIVAS5ct4FgEAAKUCAAAVAAAAAAAAAAAAAACAASgFAABwcHQvc2xpZGVzL3NsaWRlMS54bWxQSwUGAAAAAAcABwDdAQAAcQYAAAAA",
      "d1c67a19b519e104304d948753252708", "829af36d24551cb145292107434d1280",
    ),
  ]
  for (fixture, body_hash, table_hash) in cases {
    let input = @base64.decode(fixture[:])
    let preview = @core.open_single(open_session(input).page(0))
    assert_eq(preview.manifest.tables[0].id, "chart-1")
    assert_eq(preview.manifest.tables[0].part, table_hash)
    assert_eq(preview.part(table_hash)[:4], b"PAR1"[:])
    if body_hash == "5201120b52a03ba4bad8450ce3b581fe" {
      // The same chart is owned by the master instead of the slide body.
      let pkg = @ooxml.open_ooxml(input)
      let master = @utf8.decode(pkg.read("ppt/slides/slide1.xml")).replace(
        old="p:sld ", new="p:sldMaster ",
      ).replace(old="</p:sld>", new="</p:sldMaster>")
      let with_master = pptx_test_zip([
        ("_rels/.rels", @utf8.decode(pkg.read("_rels/.rels"))),
        ("ppt/presentation.xml", @utf8.decode(pkg.read("ppt/presentation.xml"))),
        ("ppt/_rels/presentation.xml.rels", @utf8.decode(pkg.read("ppt/_rels/presentation.xml.rels"))),
        ("ppt/slides/slide1.xml", pptx_test_slide_prefix + pptx_test_slide_suffix),
        ("ppt/slides/_rels/slide1.xml.rels", "<Relationships><Relationship Id='l' Type='x/slideLayout' Target='../slideLayouts/layout.xml'/></Relationships>"),
        ("ppt/slideLayouts/layout.xml", "<p:sldLayout xmlns:p='http://schemas.openxmlformats.org/presentationml/2006/main'/>"),
        ("ppt/slideLayouts/_rels/layout.xml.rels", "<Relationships><Relationship Id='m' Type='x/slideMaster' Target='../slideMasters/master.xml'/></Relationships>"),
        ("ppt/slideMasters/master.xml", master),
        ("ppt/slideMasters/_rels/master.xml.rels", @utf8.decode(pkg.read("ppt/slides/_rels/slide1.xml.rels"))),
        ("ppt/charts/chart1.xml", @utf8.decode(pkg.read("ppt/charts/chart1.xml"))),
      ])
      let master_page = @core.open_single(open_session(with_master).page(0))
      assert_eq(master_page.manifest.tables[0].id, "chart-1")
      assert_eq(master_page.part(master_page.manifest.tables[0].part)[:4], b"PAR1"[:])
    }
    let result = convert(input)
    let doc = @core.open_single(result.bdf)
    assert_eq(pptx_body_layer(doc.manifest).object, body_hash)
    assert_eq(doc.manifest.tables.length(), 1)
    assert_eq(doc.manifest.tables[0].id, "chart-1")
    assert_eq(doc.manifest.tables[0].part, table_hash)
  }
}

///|
test "PPTX shared chart routing keeps legacy additional features" {
  for
    xml in [
      "<chartSpace><chart><plotArea><dTable/></plotArea></chart></chartSpace>", "<chartSpace><chart><plotArea><catAx><title/></catAx></plotArea></chart></chartSpace>",
      "<chartSpace><chart><plotArea><barChart><dLbls><dLbl><tx/></dLbl></dLbls></barChart></plotArea></chart></chartSpace>",
    ] {
    assert_true(
      @drawingml.chart_needs_legacy(
        pptx_shared_chart_node(pptx_parse_xml(xml), 0),
      ),
    )
  }
}

///|
test "PPTX chart tick and bar properties use qualified XML names" {
  for uri in [
    "http://schemas.openxmlformats.org/drawingml/2006/chart",
    "http://purl.oclc.org/ooxml/drawingml/chart",
  ] {
    for (attrs, bar) in [
      ("val='col' q:val='bar'", Some("col")),
      ("q:val='bar' val='col'", Some("col")),
      ("c:val='bar'", None),
      ("q:val='bar'", None),
      ("val='bar'", Some("bar")),
    ] {
      let xml =
        "<chartSpace xmlns='" + uri + "' xmlns:c='" + uri +
        "' xmlns:q='urn:foreign'><catAx><q:tickLblPos val='none'/>" +
        "<c:tickLblPos val='nextTo' q:val='none'/></catAx>" +
        "<dateAx><c:tickLblPos q:val='none' val='nextTo'/></dateAx>" +
        "<valAx><tickLblPos c:val='none'/></valAx>" +
        "<barChart><q:barDir val='bar'/><barDir " + attrs +
        "/><q:barDir val='bar'/></barChart>" +
        "<bar3DChart><q:barDir val='bar'/></bar3DChart></chartSpace>"
      let chart = pptx_shared_chart_node(pptx_parse_xml(xml), 0)
      assert_eq(
        chart.child("catAx").unwrap().children_named("tickLblPos").length(),
        1,
      )
      for axis in ["catAx", "dateAx"] {
        let tick = chart.child(axis).unwrap().child("tickLblPos").unwrap()
        assert_eq(tick.attrs.get("val"), Some("nextTo"))
      }
      let tick = chart.child("valAx").unwrap().child("tickLblPos").unwrap()
      assert_eq(tick.attrs.get("val"), None)
      let directions = chart.child("barChart").unwrap().children_named("barDir")
      assert_eq(directions.length(), 1)
      assert_eq(directions[0].attrs.get("val"), bar)
      assert_true(chart.child("bar3DChart").unwrap().child("barDir") is None)
    }
  }
}
