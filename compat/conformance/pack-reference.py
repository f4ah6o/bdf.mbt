#!/usr/bin/env python3
"""Pack independently generated fixed Go suite; never generate candidate expectations."""
import hashlib, json, pathlib, struct, sys
root = pathlib.Path(sys.argv[1])
out = pathlib.Path(sys.argv[2])
checks = json.loads(pathlib.Path(__file__).with_name('reference-sha256.json').read_text())
manifest = (root/'suite.json').read_bytes()
files = {p:(root/p).read_bytes() for p in checks}
assert {p:hashlib.sha256(b).hexdigest() for p,b in files.items()} == checks, 'fixed reference hash mismatch'
paths = sorted(p for p in checks if p != 'suite.json')
assert len(paths) == 248 and len(json.loads(manifest)['cases']) == 248
u32 = lambda n: struct.pack('<I',n)
buffer = bytearray(u32(len(manifest))+manifest+u32(len(paths)))
for p in paths:
    name=p.encode(); data=files[p]
    buffer += u32(len(name))+name+u32(len(data))+data
out.write_bytes(buffer)
print(hashlib.sha256(buffer).hexdigest())
