// Copy into cmd/conformance-reference/main.go in the pinned upstream checkout.
// This uses upstream Build's written-to-have validation, not the MoonBit reader.
package main
import (
  "os"
  "github.com/shibukawa/bdf/conformance"
)
func main() {
  if len(os.Args) != 2 { panic("new output directory required") }
  if _, err := os.Lstat(os.Args[1]); !os.IsNotExist(err) { panic("output must not exist") }
  suite, err := conformance.Build("")
  if err != nil { panic(err) }
  if err := suite.Write(os.Args[1]); err != nil { panic(err) }
}
