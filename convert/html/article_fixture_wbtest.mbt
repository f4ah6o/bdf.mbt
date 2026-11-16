///|
// shibukawa/bdf a5e4d7a6, converter/html/testdata/math.html (MIT).
let article_math_fixture : String = "H4sIAAAAAAACA3VWzW7cNhC+71NMdXIAr9X1oSgcSYCRpgjSBA0KA2mBRQtKGq0IS6RKUl4tHAM95to+QF4p75An6YxIadfr9WXFHQ7nG37zx+S7n359dfPHh9dQu7bJFgl/oBFqk0aoIhagKOnTohNQ1MJYdGnUu2r5I+866RrMftam7RthQStwNcJHzOET3NDq9SDarkF4q3ujRJPE/kCwp0SLaSR6V2sTQaGVQ0XWrxscppMMEgcfcl3u6KPEHRSEZtOoRdVHWSKgNlilURxlb3SLSSwywt+LW+HqKHtPv7yVxGSB7AjjZDE6U69OXYFwV7TZZR/EBi1sjXQI1aQnFbDB9+/OYVvLoobc6K1FY4m9HejesZnWYnOH9hy0gVrcIQiwhZGdA9vTETLzi7jB33mbjb0Vw8LtOiSOx9NQGd3CO1a5gN+IBDTQ6hIZwk4YwQ1e7qBBRsmxlqo8B6FKQgwuk7QgcixJTK9AV+BwcAu6h3TktFQoDCjthJPEAR0CSxL2kqwUuttdJHHn+WjEfPur0QVhULBFShFpiFOQFhJmPUtamV0nMf0mrc5SWulR9vWfILR9NwpM+K+yS1opipLfGoOXnS/YC3aUAfq2QoOqwAOQV09AZkuHcDOQt3sB1zM/2jOht2pk48pfl9WglLYjztMob3RxSzkJhEzx5gUve0Wh0XdoRge+ff43uMAqjKlOOLearjkpffv8ZXJtby8AVEYUh6dm2tSztI1HwvEJ97G1ycZMzrERWv4wCSZzweFFIJDzwefwWB/2MCNztJKS9c0NrSk5ArlTvVApuB2liq2R0r0mTevz3cpN7a4Wie2Emgr9VlCyUqU/kS3Zi7ahLZ8JFluhqK7tAfvVxD4hGnRFTYGsRGOpuZzNCTk8r/QiKO2jZ/82bgbYB4VD/9+kEsgdng3QeDoOtsJfoeYKpPzWpeRGLLqukcUojYflSER1NryAFNZ8+H4FSxj+vHyg5jYfJ4sHVPhYkYjoO0Uid/2IqliKJQWiRJVGzvR4RHgu7LGo1aYENq6oiASFoToF0uqOh8nZ6b0jC8NJraLRIRR+89Rn7BEf5a3ssJSCEqyThesNjr2uxoNGOOalv+nUxx7nW7vFMbOW2CANGXd87WnbZ99SKu4YcCwWq9Uu8mmeRqGHXFGPVfhyTtg5S0t0c4962jG9ls4+hf9O5DS66Mstx5XjKTG1j/F/EOaHwjjoHxwqTh0qnx6KZ8jZiXj2at/XxXyHcr7Dvihmdw6BQx0cZqhsN2BNkUay5dkbh8hd2LtN9CQGVKVNLorb5agcYkHZ3NBT4n4daPe9Zk0kw3UqymVePEQT3DzYwgyGS7hF7HwvG6cvT3s/uO3UviQNXz+q6WlQ0zjyA5gmIaeSH/KsQI6S1Ziq7OU4u9PgUJStG9n+dT/A2mn4/gHW3GHv15aghof74YHKm/qKt5RNHvKbisc24ej+0XTfGkEe88PEwVb3TblX2VKJ+ccAX4jZsbAh1oGAa02a86PGEZX0xnC18K8ghgrsxPvnUhweYrF/M/4PmB1KQ0QKAAA="

///|
test "upstream math article extraction preserves MathML and prose" {
  let data = html_test_fixture(article_math_fixture)
  let source = @utf8.decode_lossy(data[:])
  let (selected, extracted) = article_source(source, "auto")
  assert_true(extracted)
  assert_true(selected.contains("<math>"))
  assert_true(selected.contains("<mfrac>"))
  assert_true(selected.contains("Pages write formulas"))
  assert_false(selected.contains("<nav"))
  let converted = convert(data)
  assert_true(converted.pages > 0)
  let doc = @core.open_single(converted.bdf)
  let index = @core.decode_text_index(
    doc.part(doc.manifest.views[0].text_index.unwrap()),
  )
  assert_true(index.any(fn(run) { run.text.contains("Pages write formulas") }))
}
