// Fixed Rust char::is_whitespace, unlike JS trim (which also trims BOM).
export const isBlankText = text => /^[\u0009-\u000d\u0020\u0085\u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]*$/u.test(text);
// Display::text separator thresholds at pinned cdc5be54, in page units.
// BDF stores total advance, not upstream per-character xs. Endpoint differences
// are intentionally retained as DIFF when they cross a spacing threshold.
// All nonblank run text (including its interior/leading/trailing whitespace)
// remains verbatim and in drawing order. Empty-ink records are diagnostics.
export function layoutText(runs){
 let value='',last=null;
 for(const r of runs){
  if(isBlankText(r.text))continue;
  if(last){if(Math.abs(last.y-r.y)>r.size*.5||Math.abs(r.angle)>1)value+='\n';else if(r.x-last.end>r.size*.6)value+=' ';}
  value+=r.text;last={y:r.y,end:r.x+r.advance};
 }
 return value;
}
export function pageRun(r){
 const [a,b,c,d]=r.matrix;const scale=Math.sqrt(Math.abs(a*d-b*c));
 return {text:r.text,x:r.x,y:r.y,size:r.size*scale,advance:r.advance*Math.hypot(a,b),angle:Math.atan2(b,a)*180/Math.PI};
}
