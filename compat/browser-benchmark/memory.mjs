const expectedSides = ['empty','go','moon'];
const requiredRoles = ['browser','renderer','zygote','gpu-process','utility'];

function roleKey(roles) {
  if (!roles || typeof roles !== 'object' || Array.isArray(roles)) return null;
  if (roles.browser !== 1 || !requiredRoles.every(role => Object.hasOwn(roles,role))) return null;
  const counts=Object.entries(roles).sort(([a],[b])=>a.localeCompare(b));
  if (!counts.every(([role,count])=>/^[a-z][a-z-]*$/.test(role) && Number.isSafeInteger(count) && count>0)) return null;
  return JSON.stringify(counts);
}
function pssRoleKey(reading) {
  if (!Number.isSafeInteger(reading?.pssKiB) || reading.pssKiB<=0) return null;
  return roleKey(reading.roles);
}

export function comparableMemory(arms) {
  if (!Array.isArray(arms) || arms.length!==expectedSides.length ||
      !expectedSides.every(side=>arms.filter(arm=>arm?.side===side).length===1)) return false;
  const reference=pssRoleKey(arms[0].baseline);
  if (!reference) return false;
  return arms.every(arm=>{
    // Runner diagnostics may rule a sample out, but a stored "comparable"
    // boolean cannot establish or override the numeric and topology evidence.
    if(arm.failure!=null || pssRoleKey(arm.baseline)!==reference ||
       pssRoleKey(arm.retained)!==reference || !Array.isArray(arm.trace) || arm.trace.length<2) return false;
    let previous=-1;
    for(const reading of arm.trace){
      if(pssRoleKey(reading)!==reference || !Number.isFinite(reading.ms) ||
         reading.ms<0 || reading.ms<previous) return false;
      previous=reading.ms;
    }
    return true;
  });
}

// Treat observation errors as missing evidence, not errors in conversion
// timing. The caller must still execute and validate the conversion itself.
export function capturePss(read, failures, phase) {
  try {
    return read();
  } catch (error) {
    failures.push(phase+': '+String(error));
    return null;
  }
}
