// Power data is displayable only when a future sampler proves both coverage
// and a consistent, explicit CPU/GPU/ANE domain for every included round.
export const SOC_DOMAINS = 'ane+cpu+gpu';
export const POWER_PROOF = 'continuous-complete-soc-v1';
export function comparablePowerPairs(data) {
  if (data?.methodology?.outputVerification !== 'fixture-readback-v3' || data?.methodology?.powerVerification !== POWER_PROOF || !Array.isArray(data.pairs) || !data.pairs.length) return [];
  const valid = data.pairs.every(pair => {
    const idle=pair.idle, work=pair.work;
    if (typeof pair.workflow!=='string' || !pair.workflow || !Number.isInteger(pair.documents) || pair.documents<1 || !Number.isFinite(pair.estimated_soc_j_per_document) || pair.estimated_soc_j_per_document<=0 || idle?.fields!==SOC_DOMAINS || work?.fields!==SOC_DOMAINS || !Number.isInteger(idle.count) || idle.count<2 || idle.count!==work.count || ![idle.seconds,work.seconds,idle.joules,work.joules].every(Number.isFinite) || idle.seconds<=0 || work.seconds<=0 || idle.joules<0 || work.joules<0 || Math.abs(idle.seconds-work.seconds)>Math.max(idle.seconds,work.seconds)*0.05) return false;
    const calculated=(work.joules-idle.joules/idle.seconds*work.seconds)/pair.documents;
    return calculated>0 && Math.abs(calculated-pair.estimated_soc_j_per_document)<=Math.max(1e-9,calculated*1e-6);
  });
  return valid ? data.pairs : [];
}
