// Test-only contracts. They never normalize a renderer's output.
import assert from 'node:assert/strict';
export function correctLegacyBlueReference(data) {
  const output=Buffer.from(data); let changed=0;
  assert.equal(output.length % 4,0);
  for(let i=0;i<output.length;i+=4){
    const [r,g,b,a]=output.subarray(i,i+4);
    assert.equal(a,255,'legacy reference must be opaque');
    if(r===g && b===255 && r<255){output[i+2]=r;changed++;}
    else assert.ok(r===g && g===b,'unexpected chromatic pixel requires separate review');
  }
  return {data:output,changed};
}
export function assertOmissionWarnings(actual,expected){
  assert.deepEqual([...actual].sort(),[...expected].sort(),'complete omission warning contract, including deduplication');
}
