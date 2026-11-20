// Synthetic-only. TLV and DIB helpers adapted from convert/xdw/kind7_browser_test.mjs (see LICENSE).

function concat(...parts) {
  const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let at = 0;
  for (const part of parts) { out.set(part, at); at += part.length; }
  return out;
}

function tlv(tag, value) {
  const n = value.length;
  const head = n < 0x80 ? [tag, n]
    : n < 0x100 ? [tag, 0x81, n]
    : n <= 65535 ? [tag, 0x82, n >> 8, n & 0xff] : [tag, 0x83, n >> 16, (n >> 8) & 255, n & 255];
  return concat(Uint8Array.from(head), value);
}

function base128(n) {
  const out = [n & 0x7f];
  n >>= 7;
  while (n > 0) { out.unshift((n & 0x7f) | 0x80); n >>= 7; }
  return out;
}

function prop(tag, value, cls = 0x80) {
  const head = tag < 0x1f ? [cls | tag] : [cls | 0x1f, ...base128(tag)];
  const n = value.length;
  const len = n < 0x80 ? [n] : n < 0x100 ? [0x81, n] : [0x82, n >> 8, n & 0xff];
  return concat(Uint8Array.from([...head, ...len]), value);
}

function beNum(n) {
  const bytes = [];
  let v = n;
  do { bytes.unshift(v & 0xff); v = Math.floor(v / 256); } while (v > 0);
  if (bytes[0] & 0x80) bytes.unshift(0);
  return Uint8Array.from([bytes.length, ...bytes]);
}

function beRaw(n) {
  const bytes = [];
  let v = n;
  do { bytes.unshift(v & 0xff); v = Math.floor(v / 256); } while (v > 0);
  if (bytes[0] & 0x80) bytes.unshift(0);
  return Uint8Array.from(bytes);
}

function nums(values) {
  return concat(...values.map(beNum));
}

function kindBytes(kind) {
  const hi = (kind >> 8) & 0xff;
  const lo = kind & 0xff;
  return hi & 0x80 ? Uint8Array.from([0, hi, lo]) : Uint8Array.from([hi, lo]);
}

function record(depth, kind, attrs) {
  const body = concat(
    prop(0, Uint8Array.from([depth])),
    prop(2, Uint8Array.from(kind), 0x60),
    ...attrs,
  );
  return prop(2, body, 0x60);
}

function u32le(n) {
  return Uint8Array.from([n & 0xff, (n >> 8) & 0xff, (n >> 16) & 0xff, (n >> 24) & 0xff]);
}

// One LZH block whose literal table has all 256 bytes at 8 bits, so every
// output byte is its own 8-bit code. Enough for a small properties block.
function lzhLiteral(data) {
  const bits = [];
  const put = (v, n) => { for (let i = n - 1; i >= 0; i--) bits.push((v >> i) & 1); };
  for (let offset=0; offset<data.length; offset+=65535) {
    const block=data.subarray(offset,offset+65535);
    put(block.length, 16);
    put(0, 5); put(10, 5);
    put(256, 9);
    put(0, 4); put(0, 4);
    for (const b of block) put(b, 8);
  }
  const out = new Uint8Array(Math.ceil(bits.length / 8));
  for (let i = 0; i < bits.length; i++) if (bits[i]) out[i >> 3] |= 0x80 >> (i & 7);
  return out;
}

function bmi24(width, height) {
  const b = new Uint8Array(40);
  const dv = new DataView(b.buffer);
  dv.setUint32(0, 40, true);
  dv.setUint32(4, width, true);
  dv.setInt32(8, height, true);
  dv.setUint16(12, 1, true);
  dv.setUint16(14, 24, true);
  dv.setUint32(16, 0, true);
  dv.setUint32(20, width * height * 3, true);
  return b;
}

function kind7Body() {
  // 2x2 24-bit, stride 8: red/green on top, blue/yellow below, padded
  const row0 = Uint8Array.from([0, 0, 255, 0, 255, 0, 0, 0]);
  const row1 = Uint8Array.from([255, 0, 0, 0, 255, 255, 0, 0]);
  const band = (bytes) => {
    const packed = lzhLiteral(bytes);
    return concat(u32le(packed.length), u32le(bytes.length), u32le(1), packed);
  };
  return concat(bmi24(2, 2), u32le(2), band(row0), band(row1));
}

// Self-authored rectangle from convert/xdw/implicit_lzh_wbtest.mbt.
const emf = Buffer.from('AQAAAFgAAAAAAAAAAAAAAGQAAABkAAAAAAAAAAAAAADsCQAA7AkAACBFTUYAAAEAhAAAAAMAAAABAAAAAAAAAAAAAAAAAAAAYAAAAGAAAAAZAAAAGQAAACsAAAAYAAAACgAAAAoAAABaAAAAWgAAAA4AAAAUAAAAAAAAAAAAAAAAAAAA','base64');
function vector(broken = false) {
  const payload = broken ? Uint8Array.of(0,0) : lzhLiteral(emf);
  return concat(tlv(0x80,[4]), tlv(0x81,beRaw(emf.length)), tlv(0x8a,[1]), tlv(0x86,payload));
}
function raster() {
  return concat(tlv(0x80,[7]), tlv(0x86,kind7Body()));
}
function element(depth,kind,attrs) { return record(depth, kindBytes(kind), attrs); }
function page(depth, width, drawing, referenced = false) {
  return concat(
    element(depth,0x1301,[prop(5,nums([width,2400]))]),
    element(depth+1,0x1302,[prop(52,nums([0,0]))]),
    element(depth+2,0x8010,[prop(5,nums([width,2400])),prop(7,drawing,referenced ? 0xc0 : 0x80)]),
  );
}
function name(depth,kind,label) {return element(depth,kind,[prop(4,new TextEncoder().encode(label+'\0'))]);}
function pack(properties, entries = [], entryTag = 0x64, expandedLength = properties.length) {
  const header = tlv(0x60,tlv(0x82,[10]));
  const offsets = [];
  let position=header.length;
  const chunks=entries.map(body=>{
    offsets.push(u32le(position));
    const chunk=tlv(entryTag,tlv(0x82,body));
    position+=chunk.length;
    return chunk;
  });
  const compressed=lzhLiteral(properties);
  const fields=concat(tlv(0x80,beRaw(entries.length)),tlv(0x81,concat(...offsets)),
    tlv(0x82,[0]),tlv(0x83,beRaw(expandedLength)),tlv(0x84,beRaw(compressed.length)),tlv(0x85,u32le(0)));
  return concat(header,...chunks,tlv(0x63,compressed),tlv(0x68,concat(fields,tlv(0x86,u32le(fields.length+6)))));
}
const first=page(1,2800,raster());
const root=name(0,0xc013,'Mixed');
const good=pack(concat(root,first,page(1,3600,vector())));
const bad=pack(concat(root,first,page(1,3600,vector(true))));
const shared=vector();
const ref=concat(tlv(0x81,[0]),tlv(0x82,beRaw(shared.length)));
const binder=pack(concat(
  name(0,0xc014,'Original order'),
  name(1,0xc013,'Zulu'),page(2,3600,ref,true),
  name(1,0xc013,'Empty'),
  name(1,0xc013,'Alpha'),page(2,2800,raster()),page(2,4400,ref,true),
),[shared]);

const label = Buffer.from('%Text(w');
const definitions = concat(nums([100, 0, 0, 0]), [label.length], label);
const note = concat(element(2,0x1302,[prop(52,nums([200,300]))]),
  element(3,0x8011,[prop(51,definitions),prop(100,Buffer.from('Second note','utf16le')),
    prop(5,nums([1200,500])), prop(61,beRaw(90))]));
export const fixtures = {
  mixed: good, binder, bad, first: pack(concat(root,first)),
  annotated: pack(concat(root, first, page(1,3600,vector()), note)),
  warning: pack(concat(root,first,page(1,3600,concat(tlv(0x80,[7]),tlv(0x86,[0]))))),
  empty: pack(root),
  unusedInvalid: pack(concat(root,first),[shared],0x65),
  nested: pack(concat(root,first,page(2,3600,vector()))),
  protected: pack(concat(root,first),[shared],0x67),
  oversized: pack(root,[],0x64,256*1024*1024+1),
  manyPages: pack(concat(root,...Array(20001).fill(element(1,0x1301,[]))))
};
