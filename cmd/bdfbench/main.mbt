///|
fn main {
  let args = @env.args()
  if args.length() != 4 || args[1] != "convert" {
    eprintln("usage: bdfbench convert INPUT OUTPUT.bdf")
    @env.exit(2)
  }
  try {
    let input = @fs.read_file_to_bytes(args[2])
    let result = @all.convert(input, name=args[2])
    if result.bdf.length() == 0 {
      eprintln("bdfbench: converter returned an empty BDF")
      @env.exit(1)
    }
    for warning in result.warnings {
      eprintln("bdfbench: " + warning)
    }
    @fs.write_bytes_to_file(args[3], result.bdf)
  } catch {
    error => {
      eprintln("bdfbench: " + error.to_string())
      @env.exit(1)
    }
  }
}
