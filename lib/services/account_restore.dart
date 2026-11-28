/// 첫 화면 "전에 쓰던 기록 불러오기"의 판단 로직 (Firebase 없이 테스트 가능).
enum RestoreOutcome { restored, notFound, cancelled, declined, alreadyLinked, error }

/// Google 계정이 전에 쓰던 것인지는 먼저 **연결**을 시도해야 알 수 있다.
/// - 연결 실패(이미 쓰던 계정) → 확인 후 그 계정으로 전환
/// - 연결 성공(처음 보는 계정) → 방금 연결을 되돌려 지금 기기의 데이터를 그대로 둔다
///
/// [link] 반환값은 `AuthService.linkWithGoogle` 과 같다.
Future<RestoreOutcome> restoreFromGoogle({
  required bool alreadyLinked,
  required Future<String> Function() link,
  required Future<void> Function() unlink,
  required Future<bool> Function() confirmReplace,
  required Future<bool> Function() switchAccount,
}) async {
  if (alreadyLinked) return RestoreOutcome.alreadyLinked;

  switch (await link()) {
    case 'success':
      try {
        await unlink();
      } catch (_) {
        return RestoreOutcome.error;
      }
      return RestoreOutcome.notFound;
    case 'cancelled':
      return RestoreOutcome.cancelled;
    case 'already_in_use':
      if (!await confirmReplace()) return RestoreOutcome.declined;
      return await switchAccount()
          ? RestoreOutcome.restored
          : RestoreOutcome.error;
    default:
      return RestoreOutcome.error;
  }
}
