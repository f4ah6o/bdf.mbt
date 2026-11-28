// Adapted from gaato/codecs.mbt, gaato/deflate/src/internal/fixtures/sha256.mbt.
// Licensed under Apache-2.0; see licenses/Apache-2.0.txt.

///|
let sha256_k : FixedArray[UInt32] = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4,
  0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe,
  0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f,
  0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
  0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc,
  0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116,
  0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7,
  0xc67178f2,
]

///|
fn rotr(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
fn sha256_compress(
  h : FixedArray[UInt32],
  w : FixedArray[UInt32],
) -> Unit {
  let k = sha256_k
  for i in 16..<64 {
    let w15 = w.unsafe_get(i - 15)
    let w2 = w.unsafe_get(i - 2)
    let s0 = rotr(w15, 7) ^ rotr(w15, 18) ^ (w15 >> 3)
    let s1 = rotr(w2, 17) ^ rotr(w2, 19) ^ (w2 >> 10)
    w.unsafe_set(i, w.unsafe_get(i - 16) + s0 + w.unsafe_get(i - 7) + s1)
  }
  let mut a = h.unsafe_get(0)
  let mut b = h.unsafe_get(1)
  let mut c = h.unsafe_get(2)
  let mut d = h.unsafe_get(3)
  let mut e = h.unsafe_get(4)
  let mut f = h.unsafe_get(5)
  let mut g = h.unsafe_get(6)
  let mut hh = h.unsafe_get(7)
  for i = 0; i < 64; i = i + 8 {
    // Round i + 0
    let t1 = hh + (rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)) + ((e & f) ^ (e.lnot() & g)) + k.unsafe_get(i) + w.unsafe_get(i)
    d = d + t1
    hh = t1 + (rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)) + ((a & b) ^ (a & c) ^ (b & c))
    // Round i + 1
    let t1 = g + (rotr(d, 6) ^ rotr(d, 11) ^ rotr(d, 25)) + ((d & e) ^ (d.lnot() & f)) + k.unsafe_get(i + 1) + w.unsafe_get(i + 1)
    c = c + t1
    g = t1 + (rotr(hh, 2) ^ rotr(hh, 13) ^ rotr(hh, 22)) + ((hh & a) ^ (hh & b) ^ (a & b))
    // Round i + 2
    let t1 = f + (rotr(c, 6) ^ rotr(c, 11) ^ rotr(c, 25)) + ((c & d) ^ (c.lnot() & e)) + k.unsafe_get(i + 2) + w.unsafe_get(i + 2)
    b = b + t1
    f = t1 + (rotr(g, 2) ^ rotr(g, 13) ^ rotr(g, 22)) + ((g & hh) ^ (g & a) ^ (hh & a))
    // Round i + 3
    let t1 = e + (rotr(b, 6) ^ rotr(b, 11) ^ rotr(b, 25)) + ((b & c) ^ (b.lnot() & d)) + k.unsafe_get(i + 3) + w.unsafe_get(i + 3)
    a = a + t1
    e = t1 + (rotr(f, 2) ^ rotr(f, 13) ^ rotr(f, 22)) + ((f & g) ^ (f & hh) ^ (g & hh))
    // Round i + 4
    let t1 = d + (rotr(a, 6) ^ rotr(a, 11) ^ rotr(a, 25)) + ((a & b) ^ (a.lnot() & c)) + k.unsafe_get(i + 4) + w.unsafe_get(i + 4)
    hh = hh + t1
    d = t1 + (rotr(e, 2) ^ rotr(e, 13) ^ rotr(e, 22)) + ((e & f) ^ (e & g) ^ (f & g))
    // Round i + 5
    let t1 = c + (rotr(hh, 6) ^ rotr(hh, 11) ^ rotr(hh, 25)) + ((hh & a) ^ (hh.lnot() & b)) + k.unsafe_get(i + 5) + w.unsafe_get(i + 5)
    g = g + t1
    c = t1 + (rotr(d, 2) ^ rotr(d, 13) ^ rotr(d, 22)) + ((d & e) ^ (d & f) ^ (e & f))
    // Round i + 6
    let t1 = b + (rotr(g, 6) ^ rotr(g, 11) ^ rotr(g, 25)) + ((g & hh) ^ (g.lnot() & a)) + k.unsafe_get(i + 6) + w.unsafe_get(i + 6)
    f = f + t1
    b = t1 + (rotr(c, 2) ^ rotr(c, 13) ^ rotr(c, 22)) + ((c & d) ^ (c & e) ^ (d & e))
    // Round i + 7
    let t1 = a + (rotr(f, 6) ^ rotr(f, 11) ^ rotr(f, 25)) + ((f & g) ^ (f.lnot() & hh)) + k.unsafe_get(i + 7) + w.unsafe_get(i + 7)
    e = e + t1
    a = t1 + (rotr(b, 2) ^ rotr(b, 13) ^ rotr(b, 22)) + ((b & c) ^ (b & d) ^ (c & d))
  }
  h.unsafe_set(0, h.unsafe_get(0) + a)
  h.unsafe_set(1, h.unsafe_get(1) + b)
  h.unsafe_set(2, h.unsafe_get(2) + c)
  h.unsafe_set(3, h.unsafe_get(3) + d)
  h.unsafe_set(4, h.unsafe_get(4) + e)
  h.unsafe_set(5, h.unsafe_get(5) + f)
  h.unsafe_set(6, h.unsafe_get(6) + g)
  h.unsafe_set(7, h.unsafe_get(7) + hh)
}

///|
/// The SHA-256 of `data` in lowercase hex.
fn sha256(data : BytesView) -> String {
  let h : FixedArray[UInt32] = [
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab,
    0x5be0cd19,
  ]
  let n = data.length()
  let w = FixedArray::make(64, 0U)
  let mut offset = 0
  while offset + 64 <= n {
    for i in 0..<16 {
      let p = offset + (i << 2)
      w.unsafe_set(
        i,
        (data.unsafe_get(p).to_uint() << 24) |
        (data.unsafe_get(p + 1).to_uint() << 16) |
        (data.unsafe_get(p + 2).to_uint() << 8) |
        data.unsafe_get(p + 3).to_uint(),
      )
    }
    sha256_compress(h, w)
    offset += 64
  }
  let block = FixedArray::make(64, b'\x00')
  let rem = n - offset
  for i in 0..<rem {
    block.unsafe_set(i, data.unsafe_get(offset + i))
  }
  block.unsafe_set(rem, b'\x80')
  if rem >= 56 {
    for i in 0..<16 {
      let p = i << 2
      w.unsafe_set(
        i,
        (block.unsafe_get(p).to_uint() << 24) |
        (block.unsafe_get(p + 1).to_uint() << 16) |
        (block.unsafe_get(p + 2).to_uint() << 8) |
        block.unsafe_get(p + 3).to_uint(),
      )
    }
    sha256_compress(h, w)
    for i in 0..<56 {
      block.unsafe_set(i, b'\x00')
    }
  }
  let bits = n.to_int64() * 8L
  for i in 0..<8 {
    block.unsafe_set(56 + i, (bits >> (8 * (7 - i))).to_byte())
  }
  for i in 0..<16 {
    let p = i << 2
    w.unsafe_set(
      i,
      (block.unsafe_get(p).to_uint() << 24) |
      (block.unsafe_get(p + 1).to_uint() << 16) |
      (block.unsafe_get(p + 2).to_uint() << 8) |
      block.unsafe_get(p + 3).to_uint(),
    )
  }
  sha256_compress(h, w)
  let out = StringBuilder()
  for word in h {
    for shift = 28; shift >= 0; shift = shift - 4 {
      let d = ((word >> shift) & 15U).reinterpret_as_int()
      out.write_char((if d < 10 { 48 + d } else { 87 + d }).unsafe_to_char())
    }
  }
  out.to_string()
}

///|
/// The SHA-256 of `data` in lowercase hex.
pub fn sha256_hex(data : Bytes) -> String {
  sha256(data)
}

///|
/// The hash of a part of a BDF document: the first 128 bits of its SHA-256,
/// in lowercase hex, as the manifest names it.
pub fn hash_of(data : Bytes) -> String {
  sha256_hex(data).unsafe_substring(start=0, end=32)
}
