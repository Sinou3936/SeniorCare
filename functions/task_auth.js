/**
 * Cloud Tasks 가 붙인 OIDC 토큰 확인.
 * x-cloudtasks-queuename 헤더는 누구나 붙일 수 있어 그것만으로는 부족하다.
 * [verify] (token, audience) → 토큰 payload, 서명이 틀리면 throw.
 */
async function checkTaskToken({ authorization, audience, serviceAccount, verify }) {
  const match = /^Bearer (.+)$/.exec(authorization || '');
  if (!match) return { ok: false, reason: 'no bearer token' };
  try {
    const payload = await verify(match[1], audience);
    if (payload.email !== serviceAccount) return { ok: false, reason: 'unexpected account' };
    if (payload.email_verified !== true) return { ok: false, reason: 'email not verified' };
    return { ok: true };
  } catch (error) {
    return { ok: false, reason: `invalid token: ${error.message}` };
  }
}

module.exports = { checkTaskToken };
