// Benchmark-only Worker adapter. Deliberately includes Moon's JS/base64 ABI.
import {createWasm, bytesToBase64, base64ToBytes} from './wasm-gc.js';
self.onmessage = async ({data}) => {
  try {
    if (data.init) {
      self.module = await createWasm('./wasm-gc.wasm');
      self.postMessage({ok:true,id:data.id});
    } else {
      const result = self.module.convertAny(bytesToBase64(new Uint8Array(data.bytes)),data.name);
      if (result.ok !== true || !result.bdf) throw Error(result.error ?? 'Wasm conversion failed');
      const bytes = base64ToBytes(result.bdf);
      self.postMessage({ok:true,id:data.id,result:{...result,bdf:bytes}},[bytes.buffer]);
    }
  } catch (error) {
    self.postMessage({ok:false,id:data.id,error:String(error)});
  }
};
