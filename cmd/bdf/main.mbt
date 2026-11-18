///|
async fn main {
  let selected = command(@env.args())
  match selected {
    Help => println(help)
    Version => println("bdf 0.1.0 (experimental linear-wasm CLI; ls bdf-ls/1)")
    Invalid => {
      eprintln("bdf: usage: manifest INPUT | ls INPUT | --help | --version")
      @env.exit(2)
    }
    Manifest(path) | List(path) =>
      try {
        let data = match
          @async.with_timeout_opt(2000, () => read_bounded(path)) {
          Some(bytes) => bytes
          None => {
            eprintln("bdf: input open/read timed out")
            @env.exit(1)
          }
        }
        let document = @core.open_single(data)
        let output = match selected {
          Manifest(_) => @core.manifest_json(data)
          _ => list_json(document.manifest)
        }
        println(output.stringify())
      } catch {
        _ => {
          eprintln(
            "bdf: cannot read a valid regular BDF within the input limit",
          )
          @env.exit(1)
        }
      }
  }
}
