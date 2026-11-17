///|
let max_input = 16777216

///|
suberror InputError {
  NotRegular
  TooLarge
}

///|
async fn read_bounded(path : String) -> Bytes {
  let file = @fs.open(path, mode=ReadOnly, create_mode=OpenExisting)
  defer file.close()
  // Check the opened handle, not a racy path stat. The caller bounds open time
  // too: FIFO open can block before this kind check is reached.
  if file.kind() != Regular {
    raise NotRegular
  }
  let buf : FixedArray[Byte] = FixedArray::make(max_input + 1, b'\x00')
  let mut total = 0
  while total < buf.length() {
    let n = file.read_at(
      buf,
      position=total.to_int64(),
      offset=total,
      len=buf.length() - total,
    )
    if n == 0 {
      break
    }
    total += n
  }
  if total > max_input {
    raise TooLarge
  }
  Bytes::from_array(buf[:total])
}
