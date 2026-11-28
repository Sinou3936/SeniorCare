import 'auth_service.dart';
import 'firestore_service.dart';
import 'notification_service.dart';
import 'prefs_service.dart';

/// 서버의 약·예약 기준으로 이 기기의 알람을 다시 건다. 오프라인 등 실패는 조용히 무시.
Future<void> rescheduleAlarmsFromServer() async {
  try {
    final medicines = await FirestoreService.getActiveMedicines();
    final appointments = await FirestoreService.getUpcomingAppointments();
    final notifEnabled = await PrefsService.loadNotificationEnabled();
    final hospitalNotifEnabled = await PrefsService.loadHospitalNotificationEnabled();
    // cancelAll() 포함된 rescheduleAllAlarms 먼저 실행 후 병원 알람 재등록
    if (notifEnabled) await NotificationService.rescheduleAllAlarms(medicines);
    if (hospitalNotifEnabled) {
      await NotificationService.rescheduleAppointmentAlarms(appointments);
    }
  } catch (_) {
    // 기존 알람 유지, 다음 실행/온라인 복귀 때 재등록
  }
}

/// 전에 쓰던 Google 계정으로 전환하고, 기기에 남은 이전 계정의 흔적을 정리한다.
Future<bool> switchToExistingAccount() async {
  // 이전 계정 문서에 이 기기의 알림 토큰이 남으면 알림이 두 번 올 수 있어 먼저 지운다
  try {
    await FirestoreService.clearFcmToken();
  } catch (_) {}

  final switched = await AuthService.signInWithExistingAccount();
  if (!switched) {
    await NotificationService.registerFcmToken();
    return false;
  }

  // 여기부터는 이미 전환됨 — 정리 실패가 있어도 성공으로 본다
  try {
    await NotificationService.cancelEverything(); // 이전 계정의 알람 제거
    await PrefsService.clearLinkedSeniorUid();
    final seniorUid = await FirestoreService.getLinkedSeniorUid();
    if (seniorUid != null) await PrefsService.saveLinkedSeniorUid(seniorUid);
  } catch (_) {}
  await NotificationService.registerFcmToken();
  return true;
}
