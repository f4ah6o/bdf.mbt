///|
test "Markdown bridge returns the selected layer diagnostic without a partial result" {
  // Synthetic BDF with a valid body followed by a missing object.
  let data = "YmRmAAEAAAAgAAAAAAAAAGoBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1ldGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJib2R5Iiwia2luZCI6ImZpeGVkIiwicGFnZXMiOlt7InciOjIwMCwiaCI6MjAwLCJsYXllcnMiOlt7InJvbGUiOiJib2R5Iiwib2JqIjoiYzY0MmNkNzg0MjBlMzFjNzU0ZjQ0OWI4OWVlZTk4MDcifSx7InJvbGUiOiJib2R5Iiwib2JqIjoiODVmMjRkYzkwY2Y5MTlmYzVmZTEzZTNlZDVhMjhjMTAifV19XX1dLCJwYXJ0cyI6W3siaCI6Ijg1ZjI0ZGM5MGNmOTE5ZmM1ZmUxM2UzZWQ1YTI4YzEwIiwidCI6Im9iaiIsImVuYyI6ImlkZW50aXR5IiwibGVuIjo4OCwic2l6ZSI6ODgsIm9mZiI6MH1dfUJPQkoBAAAAAAAgQQAAjEIAAIxCAAAAAAIADkF2YWlsYWJsZSBib2R5AAABAQpzYW5zLXNlcmlmkAEAAAAaGgAAAEBBcQAAMAEAACBBAACMQgAAjEJxCwA="
  let result = @json.parse(wasm_markdown(data, "none"))
  assert_eq(
    result,
    @json.parse(
      error_json(
        "Markdown を書き出せませんでした: markdownbdf: object c642cd78420e31c754f449b89eee9807 missing or invalid",
      ),
    ),
  )
}
