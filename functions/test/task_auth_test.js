/** checkTaskToken — Cloud Tasks 가 보낸 요청인지 판단 (검증 함수는 가짜로 주입) */
const assert = require('assert');
const { checkTaskToken } = require('../task_auth');

const SA = 'demo@appspot.gserviceaccount.com';
const AUD = 'https://example.test/fn';
const verifier = (payload) => async (token, audience) => {
  if (token !== 'good' || audience !== AUD) throw new Error('bad token');
  return payload;
};
const check = (authorization, payload = { email: SA, email_verified: true }) =>
  checkTaskToken({ authorization, audience: AUD, serviceAccount: SA, verify: verifier(payload) });

const tests = {
  '큐 서비스 계정의 정상 토큰': async () => assert.deepStrictEqual(await check('Bearer good'), { ok: true }),
  '헤더가 없으면 거부': async () => assert.strictEqual((await check(undefined)).ok, false),
  'Bearer 형식이 아니면 거부': async () => assert.strictEqual((await check('good')).ok, false),
  '서명·대상이 틀린 토큰 거부': async () => assert.strictEqual((await check('Bearer forged')).ok, false),
  '다른 서비스 계정 거부': async () =>
    assert.strictEqual((await check('Bearer good', { email: 'x@y.com', email_verified: true })).ok, false),
  '이메일 미확인 거부': async () =>
    assert.strictEqual((await check('Bearer good', { email: SA, email_verified: false })).ok, false),
  '거부할 때 로그에 남길 이유를 준다': async () => assert.ok((await check(undefined)).reason),
};

(async () => {
  let failed = 0;
  for (const [name, fn] of Object.entries(tests)) {
    try {
      await fn();
      console.log(`  ok   ${name}`);
    } catch (e) {
      failed++;
      console.log(`  FAIL ${name}: ${e.message}`);
    }
  }
  console.log(`\n${Object.keys(tests).length}개 중 ${failed}개 실패`);
  process.exit(failed ? 1 : 0);
})();
