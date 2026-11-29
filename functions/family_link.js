/**
 * 가족 연결 — 코드 확인과 연결을 서버에서 처리 (앱은 코드만 보낸다)
 */

const CODE_TTL_MS = 60 * 60 * 1000;
const WINDOW_MS = 10 * 60 * 1000;
const MAX_ATTEMPTS = 5;
// 앱의 코드 문자 집합과 동일 (I, O, 0, 1 제외)
const CODE_PATTERN = /^[A-HJ-NP-Z2-9]{6}$/;

/** reason: 'code-not-found' | 'code-expired' | 'too-many-attempts' */
class LinkError extends Error {
  constructor(reason) {
    super(reason);
    this.reason = reason;
  }
}

/** 계정당 [WINDOW_MS] 안에 [MAX_ATTEMPTS] 번까지 (linkAttempts 는 클라이언트 접근 불가) */
async function countAttempt(db, uid, nowMs) {
  const ref = db.collection('linkAttempts').doc(uid);
  const allowed = await db.runTransaction(async (tx) => {
    const prev = (await tx.get(ref)).data();
    const inWindow = prev && nowMs - prev.windowStartMs < WINDOW_MS;
    const count = inWindow ? prev.count : 0;
    if (count >= MAX_ATTEMPTS) return false;
    tx.set(ref, {
      windowStartMs: inWindow ? prev.windowStartMs : nowMs,
      count: count + 1,
    });
    return true;
  });
  if (!allowed) throw new LinkError('too-many-attempts');
}

async function linkFamily({ db, FieldValue, uid, code, nowMs }) {
  await countAttempt(db, uid, nowMs);

  const normalized = String(code || '').trim().toUpperCase();
  if (!CODE_PATTERN.test(normalized)) throw new LinkError('code-not-found');

  const users = db.collection('users');
  return db.runTransaction(async (tx) => {
    const codeSnap = await tx.get(db.collection('codes').doc(normalized));
    if (!codeSnap.exists) throw new LinkError('code-not-found');
    // 문서의 createdAt 은 폰 시계 값이라, 서버가 남긴 생성 시각으로 만료 판단
    if (nowMs - codeSnap.createTime.toMillis() >= CODE_TTL_MS) {
      throw new LinkError('code-expired');
    }

    const seniorUid = codeSnap.data().ownerUid;
    const familyRef = users.doc(uid);
    const previousUid = (await tx.get(familyRef)).data()?.linkedSeniorUid;
    const previousSnap =
      previousUid && previousUid !== seniorUid
        ? await tx.get(users.doc(previousUid))
        : null;

    tx.set(familyRef, { linkedSeniorUid: seniorUid }, { merge: true });
    tx.set(users.doc(seniorUid), { linkedFamilyUids: FieldValue.arrayUnion(uid) }, { merge: true });
    // 이전 어르신 목록에 남으면 그분의 미복용 알림이 계속 온다
    if (previousSnap?.exists) {
      tx.update(previousSnap.ref, { linkedFamilyUids: FieldValue.arrayRemove(uid) });
    }
    return { seniorUid };
  });
}

module.exports = { linkFamily, LinkError, CODE_TTL_MS, WINDOW_MS, MAX_ATTEMPTS };
