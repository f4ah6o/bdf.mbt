///|
let help = "Usage: bdf --help | --version | manifest INPUT | ls INPUT\nRead-only single-file BDF inspection; maximum input 16777216 bytes.\nls emits bdf-ls/1 JSON; no output-file option."

///|
#derive(Eq, Debug)
priv enum Command {
  Help
  Version
  Manifest(String)
  List(String)
  Invalid
}

///|
fn command(args : Array[String]) -> Command {
  match args {
    [_, "--help"] => Help
    [_, "--version"] => Version
    [_, "manifest", path] if path != "" => Manifest(path)
    [_, "ls", path] if path != "" => List(path)
    _ => Invalid
  }
}
