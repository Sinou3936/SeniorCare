/**
 * linkFamily — Firestore 에뮬레이터 대상 테스트 (demo- 프로젝트만 사용)
 * 실행: firebase emulators:exec --only firestore --project demo-yakbom "node functions/test/family_link_test.js"
 */
const assert = require('assert');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { linkFamily, LinkError, MAX_ATTEMPTS, CODE_TTL_MS, WINDOW_MS } = require('../family_link');

if (!process.env.FIRESTORE_EMULATOR_HOST) {
  console.error('에뮬레이터에서만 실행하세요 (FIRESTORE_EMULATOR_HOST 없음)');
  process.exit(1);
}
initializeApp({ projectId: 'demo-yakbom' });
const db = getFirestore();

const link = (uid, code, nowMs = Date.now()) =>
  linkFamily({ db, FieldValue, uid, code, nowMs });
const data = async (path) => (await db.doc(path).get()).data();

async function reset() {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  await fetch(`http://${host}/emulator/v1/projects/demo-yakbom/databases/(default)/documents`, { method: 'DELETE' });
  await db.doc('users/senior').set({ code: 'ABC234' });
  await db.doc('codes/ABC234').set({ ownerUid: 'senior' });
  await db.doc('users/senior2').set({ code: 'XYZ789' });
  await db.doc('codes/XYZ789').set({ ownerUid: 'senior2' });
}

async function rejects(promise, reason) {
  await assert.rejects(promise, (e) => e instanceof LinkError && e.reason === reason);
}

const tests = {
  '맞는 코드: 양쪽에 연결이 기록되고 어르신 uid 반환': async () => {
    assert.deepStrictEqual(await link('fam', 'ABC234'), { seniorUid: 'senior' });
    assert.strictEqual((await data('users/fam')).linkedSeniorUid, 'senior');
    assert.deepStrictEqual((await data('users/senior')).linkedFamilyUids, ['fam']);
  },
  '소문자·공백이 섞여도 같은 코드로 인정': async () => {
    assert.deepStrictEqual(await link('fam', ' abc234 '), { seniorUid: 'senior' });
  },
  '한 코드로 보호자 여러 명 연결 가능': async () => {
    await link('famA', 'ABC234');
    await link('famB', 'ABC234');
    assert.deepStrictEqual((await data('users/senior')).linkedFamilyUids, ['famA', 'famB']);
  },
  '없는 코드': async () => {
    await rejects(link('fam', 'QQQQQQ'), 'code-not-found');
    assert.strictEqual(await data('users/fam'), undefined);
  },
  '형식이 틀린 코드(경로 조작 포함)': async () => {
    await rejects(link('fam', 'AB/../x'), 'code-not-found');
    await rejects(link('fam', ''), 'code-not-found');
    await rejects(link('fam', undefined), 'code-not-found');
  },
  '발급 후 60분이 지나면 만료 (서버 생성 시각 기준)': async () => {
    await rejects(link('fam', 'ABC234', Date.now() + CODE_TTL_MS + 1000), 'code-expired');
    assert.strictEqual((await data('users/senior')).linkedFamilyUids, undefined);
  },
  '다른 어르신과 연결돼 있었으면 이전 목록에서 빠진다': async () => {
    await link('fam', 'ABC234');
    await link('fam', 'XYZ789');
    assert.strictEqual((await data('users/fam')).linkedSeniorUid, 'senior2');
    assert.deepStrictEqual((await data('users/senior')).linkedFamilyUids, []);
    assert.deepStrictEqual((await data('users/senior2')).linkedFamilyUids, ['fam']);
  },
  '시도 제한: 창 안에서 최대 횟수를 넘으면 맞는 코드도 거부': async () => {
    const now = Date.now();
    for (let i = 0; i < MAX_ATTEMPTS; i++) await rejects(link('fam', 'QQQQQQ', now), 'code-not-found');
    await rejects(link('fam', 'ABC234', now), 'too-many-attempts');
  },
  '시도 제한은 창이 지나면 풀리고, 다른 계정에는 영향 없음': async () => {
    const now = Date.now();
    for (let i = 0; i < MAX_ATTEMPTS; i++) await rejects(link('fam', 'QQQQQQ', now), 'code-not-found');
    await link('other', 'ABC234', now);
    await link('fam', 'ABC234', now + WINDOW_MS + 1);
  },
};

(async () => {
  let failed = 0;
  for (const [name, fn] of Object.entries(tests)) {
    await reset();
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
