import 'package:android_intent_plus/android_intent.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:flutter/services.dart';
import '../models/medicine.dart';
import '../models/appointment.dart';
import '../utils/medicine_schedule.dart';
import 'firestore_service.dart';
import 'prefs_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {}

class NotificationService {
  static final _messaging = FirebaseMessaging.instance;
  static final _local = FlutterLocalNotificationsPlugin();

  static const _channelId = 'medicine_reminders';
  static const _channelName = '복약 알림';
  static const _alarmChannelId = 'medicine_alarms';
  static const _alarmChannelName = '복약 알람';

  // 일반 알림 (병원, 테스트, FCM 포그라운드)
  static const _notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  // 복약 슬롯 알람 전용 — fullScreenIntent(화면 OFF 시 풀스크린 자동 표시) + 채널 소리
  // → 화면 ON: 배너 + 소리 + 진동, 화면 OFF: 풀스크린 + playAlarm (시작 ~1초 채널음과 겹침)
  static const _alarmNotificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _alarmChannelId,
      _alarmChannelName,
      importance: Importance.max,
      priority: Priority.max,
      fullScreenIntent: true,
      playSound: true,
    ),
  );

  // 알람 인텐트로 앱이 깨어났을 때 라우팅 콜백 (main.dart에서 등록)
  // time = "08:00", screenOn = 깨어난 순간 화면이 켜져 있었는지(true=배너 탭 → 홈, false=OFF 자동 → 풀스크린)
  static void Function(String time, bool screenOn)? onAlarmTapped;

  static Future<void> init() async {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    await _messaging.requestPermission(alert: true, badge: true, sound: true);

    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Seoul'));

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _local.initialize(
      settings: const InitializationSettings(android: androidSettings),
      onDidReceiveNotificationResponse: _onNotificationResponse,
    );

    // 일반 알림 채널
    await _local
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel(
          _channelId,
          _channelName,
          importance: Importance.high,
          enableVibration: true,
        ));

    // 복약 알람 채널 (최대 중요도, fullScreenIntent용) — 소리 + 진동
    // 화면 ON: 배너 + 소리 + 진동 / 화면 OFF: 풀스크린에서 playAlarm
    await _local
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel(
          _alarmChannelId,
          _alarmChannelName,
          importance: Importance.max,
          enableVibration: true,
          playSound: true,
        ));

    await Permission.notification.request();
    await Permission.scheduleExactAlarm.request();
    await _requestBatteryOptimizationExemption();

    FirebaseMessaging.onMessage.listen(_showLocal);

    // FCM 토큰 등록은 네트워크 필요 — 오프라인에서 getToken()이 멈추면 init()이 막혀
    // runApp까지 못 가 앱이 안 뜸(B5). await 없이 백그라운드로 처리해 UI를 안 막는다.
    _registerFcmTokenInBackground();
  }

  /// FCM 토큰 가져와 저장 (네트워크 필요, UI 비차단·오프라인 안전)
  static Future<void> _registerFcmTokenInBackground() async {
    try {
      final token = await _messaging.getToken();
      if (token != null) await FirestoreService.saveFcmToken(token);
      _messaging.onTokenRefresh.listen(FirestoreService.saveFcmToken);
    } catch (_) {
      // 오프라인 등 실패 시 무시 — 온라인 복귀/다음 실행 때 등록됨
    }
  }

  /// 지금 로그인한 계정에 이 기기의 FCM 토큰 저장 (계정 전환 후). 실패는 무시.
  static Future<void> registerFcmToken() async {
    try {
      final token = await _messaging.getToken();
      if (token != null) await FirestoreService.saveFcmToken(token);
    } catch (_) {}
  }

  /// 이 기기에 걸린 모든 알람·알림(복약·병원·스누즈)과 알람 관련 저장값 제거
  /// — 데이터 초기화, 계정 전환에서 사용
  static Future<void> cancelEverything() async {
    await _local.cancelAll();
    await PrefsService.saveScheduledAlarmIds(const []);
    await PrefsService.saveMedicineSchedule(const {});
  }

  /// 알림 응답 콜백 — 알람 인텐트로 앱이 깨어났을 때(풀스크린 자동실행 또는 배너 탭)
  /// - 화면 OFF였음(자동실행): 풀스크린 알람 화면으로 이동
  /// - 화면 ON이었음(사용자 배너 탭): 풀스크린 안 띄우고 앱만 정상적으로 열림
  static Future<void> _onNotificationResponse(NotificationResponse response) async {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    final screenOn = await wasScreenOnAtLaunch();
    onAlarmTapped?.call(payload, screenOn); // 화면 OFF→풀스크린, ON→홈 (main.dart에서 분기)
  }

  /// 콜드스타트 상태에서 알람으로 앱이 실행됐는지 확인 — payload = "08:00"
  static Future<String?> getLaunchAlarmTime() async {
    final details = await _local.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp == true) {
      return details?.notificationResponse?.payload;
    }
    return null;
  }

  /// 알람으로 앱이 깨어난 순간 화면이 켜져 있었는지 (네이티브)
  /// true = 사용자가 배너 탭(화면 ON), false = 화면 OFF에서 풀스크린 자동실행
  static Future<bool> wasScreenOnAtLaunch() async {
    try {
      const channel = MethodChannel('yakbom/battery');
      final result = await channel.invokeMethod<bool>('wasScreenOnAtLaunch');
      return result ?? true;
    } catch (_) {
      return true;
    }
  }

  /// 방해금지(DND) 모드가 켜져 있는지 (네이티브) — 켜져 있으면 알람 소리 스킵
  static Future<bool> isDndActive() async {
    try {
      const channel = MethodChannel('yakbom/battery');
      final result = await channel.invokeMethod<bool>('isDndActive');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  // ── 슬롯 단위 알람 ────────────────────────────────────────

  /// 슬롯 알람 ID: "08:00" → 50480 (스누즈 등 슬롯시각 기준용으로만 잔존)
  static int _slotNotificationId(String time) {
    final parts = time.split(':');
    final hour = int.parse(parts[0]);
    final minute = int.parse(parts[1]);
    return 50000 + hour * 60 + minute;
  }

  // ── 윈도우(날짜별) 알람 ID ────────────────────────────────
  static const int _windowDays = 7;

  static int _dayCode(DateTime date) =>
      DateTime(date.year, date.month, date.day)
          .difference(DateTime(2020, 1, 1))
          .inDays; // 2026 ≈ 2380

  static int _timeCode(String time) {
    final p = time.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]); // 0..1439
  }

  /// 윈도우 메인 알람 ID (1억대, int32 안전)
  static int _windowedSlotId(DateTime date, String time) =>
      100000000 + _dayCode(date) * 2000 + _timeCode(time);

  /// 윈도우 리마인더 ID (2억대)
  static int _windowedReminderId(DateTime date, String time) =>
      200000000 + _dayCode(date) * 2000 + _timeCode(time);

  /// 전체 활성 약을 슬롯 단위로 재등록 + 캐시 갱신 (메인 진입점)
  static Future<void> rescheduleAllAlarms(List<Medicine> medicines) async {
    await _cancelLegacyAlarmsOnce();
    // 이전 윈도우 ID 기반으로 복약 알림만 취소 (병원 알람·사용자 스누즈는 보존)
    await cancelAllSlotAlarms(includeSnooze: false);
    await _scheduleSlotAlarms(medicines);
    await rebuildScheduleCache(medicines);
  }

  /// 1회성 마이그레이션: 옛 버전(v1.0.4 이전)이 무한반복으로 걸어둔 슬롯 알람 유령 제거.
  /// 옛 스킴 ID = 메인 50000+(h*60+m), 리마인더 70000+(h*60+m). 앱 데이터 삭제로는
  /// 안 지워지므로(시스템 AlarmManager) 업그레이드 사용자에게 남는다. 병원 알람(20000000+)은 미접촉.
  static Future<void> _cancelLegacyAlarmsOnce() async {
    if (await PrefsService.loadLegacyAlarmsCleared()) return;
    for (var t = 0; t <= 1439; t++) {
      await _local.cancel(id: 50000 + t); // 옛 메인
      await _local.cancel(id: 70000 + t); // 옛 리마인더
    }
    await PrefsService.saveLegacyAlarmsCleared(true);
  }

  /// 앞으로 [_windowDays]일치를 (날짜, 슬롯시각) 단위로 개별 스케줄.
  /// 각 날짜에 활성인 약만 그날 알람에 묶는다. 무한반복(matchDateTimeComponents) 미사용.
  /// 스케줄한 ID를 prefs에 저장해 다음 재등록 때 전부 취소(고아 방지).
  static Future<void> _scheduleSlotAlarms(List<Medicine> medicines) async {
    final now = tz.TZDateTime.now(tz.local);
    final today = DateTime(now.year, now.month, now.day);
    final scheduledIds = <int>[];

    for (var i = 0; i < _windowDays; i++) {
      final date = today.add(Duration(days: i));

      // 이 날짜에 활성인 슬롯시각별 약 묶기
      final Map<String, List<Medicine>> timeToMeds = {};
      for (final m in medicines) {
        for (final t in m.times) {
          if (MedicineSchedule.isSlotActiveOn(
              m.startDate, t, m.durationDays, date)) {
            timeToMeds.putIfAbsent(t, () => []).add(m);
          }
        }
      }

      for (final entry in timeToMeds.entries) {
        final time = entry.key;
        final meds = entry.value;
        final parts = time.split(':');
        if (parts.length != 2) continue;
        final hour = int.tryParse(parts[0]);
        final minute = int.tryParse(parts[1]);
        if (hour == null || minute == null) continue;

        final scheduledTime = tz.TZDateTime(
            tz.local, date.year, date.month, date.day, hour, minute);
        if (!scheduledTime.isAfter(now)) continue; // 과거(오늘 지난 슬롯) 스킵

        final names = meds.map((m) => m.name).toList();
        final timeLabel = _koreanTimeLabel(hour, minute);
        final allTopical = meds.every((m) => m.type == MedicineType.topical);
        final verb = allTopical ? '바르실' : '드실';
        final verbPast = allTopical ? '바르셨어요' : '드셨어요';

        // 메인 알람 (fullScreenIntent + 채널음)
        final slotId = _windowedSlotId(date, time);
        await _local.zonedSchedule(
          id: slotId,
          title: '$timeLabel 약 $verb 시간이에요',
          body: names.join(', '),
          scheduledDate: scheduledTime,
          notificationDetails: _alarmNotificationDetails,
          androidScheduleMode: AndroidScheduleMode.alarmClock,
          payload: time,
        );
        scheduledIds.add(slotId);

        // 자동 +10분 리마인더 (one-shot)
        final reminderId = _windowedReminderId(date, time);
        await _local.zonedSchedule(
          id: reminderId,
          title: '$timeLabel 약, 아직 안 $verbPast?',
          body: names.join(', '),
          scheduledDate: scheduledTime.add(const Duration(minutes: 10)),
          notificationDetails: _notificationDetails,
          androidScheduleMode: AndroidScheduleMode.alarmClock,
        );
        scheduledIds.add(reminderId);
      }
    }

    await PrefsService.saveScheduledAlarmIds(scheduledIds);
  }

  /// "08:00" → "오전 8시", "13:30" → "오후 1시 30분"
  static String _koreanTimeLabel(int hour, int minute) {
    final period = hour < 12 ? '오전' : '오후';
    var h = hour % 12;
    if (h == 0) h = 12;
    final base = '$period $h시';
    return minute == 0 ? base : '$base $minute분';
  }

  /// 슬롯 리마인더 취소 (복용 완료 또는 10분 후 다시 버튼 시)
  /// 오늘자 슬롯 리마인더 취소 (복용완료/닫기용)
  static Future<void> cancelSlotReminder(String time) async {
    final now = tz.TZDateTime.now(tz.local);
    await _local.cancel(
        id: _windowedReminderId(DateTime(now.year, now.month, now.day), time));
  }

  /// 오늘자 슬롯 메인 알람 알림 취소 — 진동/소리 정지용
  static Future<void> cancelSlotAlarm(String time) async {
    final now = tz.TZDateTime.now(tz.local);
    await _local.cancel(
        id: _windowedSlotId(DateTime(now.year, now.month, now.day), time));
  }

  /// 등록된 복약 알림 전부 취소 (윈도우 메인 알람 + 리마인더, 옵션상 스누즈)
  /// 병원 예약 알람(20000000+)은 건드리지 않음
  /// [includeSnooze] 재스케줄(rescheduleAllAlarms) 시엔 false — 사용자가 누른 스누즈는 보존
  static Future<void> cancelAllSlotAlarms({bool includeSnooze = true}) async {
    // 이전에 스케줄한 윈도우 알람 전부 취소 (고아 방지)
    final ids = await PrefsService.loadScheduledAlarmIds();
    for (final id in ids) {
      await _local.cancel(id: id);
    }
    // 스누즈는 슬롯시각 기반이라 캐시로 별도 취소
    if (includeSnooze) {
      final schedule = await PrefsService.loadMedicineSchedule();
      for (final time in schedule.keys) {
        await _local.cancel(id: 60000 + _slotNotificationId(time));
      }
    }
    await PrefsService.saveScheduledAlarmIds(const []);
  }

  /// SharedPreferences 약 스케줄 캐시 갱신
  static Future<void> rebuildScheduleCache(List<Medicine> medicines) async {
    final Map<String, List<Map<String, String>>> schedule = {};
    for (final m in medicines) {
      for (final t in m.times) {
        schedule.putIfAbsent(t, () => []).add({'id': m.id, 'name': m.name});
      }
    }
    await PrefsService.saveMedicineSchedule(schedule);
  }

  /// 10분 후 다시 알림 (스누즈) — 일반 배너, 풀스크린 없음
  /// payload 없음 → 탭해도 알람 화면 안 뜨고 그냥 앱 홈으로 진입
  static Future<void> scheduleSnoozeAlarm({
    required String time,
    required List<String> medicineNames,
    required DateTime scheduledAt,
  }) async {
    final tzTime = tz.TZDateTime(
      tz.local,
      scheduledAt.year, scheduledAt.month, scheduledAt.day,
      scheduledAt.hour, scheduledAt.minute,
    );
    await _local.zonedSchedule(
      id: 60000 + _slotNotificationId(time),
      title: '아직 복약하지 않으셨나요? 💊',
      body: medicineNames.join(', '),
      scheduledDate: tzTime,
      notificationDetails: _notificationDetails,
      androidScheduleMode: AndroidScheduleMode.alarmClock,
    );
  }

  // ── 병원 예약 알람 ────────────────────────────────────────

  static Future<void> scheduleAppointmentAlarm(Appointment appointment) async {
    final enabled = await PrefsService.loadHospitalNotificationEnabled();
    if (!enabled) return;
    final notifyTime = appointment.date.subtract(const Duration(hours: 2));
    final now = tz.TZDateTime.now(tz.local);
    final tzNotifyTime = tz.TZDateTime(
      tz.local,
      notifyTime.year, notifyTime.month, notifyTime.day,
      notifyTime.hour, notifyTime.minute,
    );
    if (tzNotifyTime.isBefore(now)) return;

    await _local.zonedSchedule(
      id: _appointmentNotificationId(appointment.id),
      title: '병원 예약 알림',
      body: '${appointment.hospitalName} 예약이 2시간 후에 있어요!',
      scheduledDate: tzNotifyTime,
      notificationDetails: _notificationDetails,
      androidScheduleMode: AndroidScheduleMode.alarmClock,
    );
  }

  static Future<void> rescheduleAppointmentAlarms(List<Appointment> appointments) async {
    for (final a in appointments) {
      await scheduleAppointmentAlarm(a);
    }
  }

  static Future<void> cancelAppointmentAlarm(String appointmentId) async {
    await _local.cancel(id: _appointmentNotificationId(appointmentId));
  }

  static int _appointmentNotificationId(String appointmentId) {
    return 20000000 + (appointmentId.hashCode.abs() % 1000000);
  }

  // ── 기타 ─────────────────────────────────────────────────

  // ignore: invalid_use_of_visible_for_testing_member
  static int slotNotificationIdForTest(String time) => _slotNotificationId(time);

  static Future<void> sendTestNotification() async {
    final scheduledTime = tz.TZDateTime.now(tz.local).add(const Duration(seconds: 5));
    await _local.zonedSchedule(
      id: 99999,
      title: '알림 테스트',
      body: '예약 알림이 정상 동작합니다!',
      scheduledDate: scheduledTime,
      notificationDetails: _notificationDetails,
      androidScheduleMode: AndroidScheduleMode.alarmClock,
    );
  }

  /// 시스템 사운드 설정 열기 — 사용자가 "알람 소리"를 변경하면 풀스크린 playAlarm이 따라감
  static Future<void> openAlarmSoundSettings() async {
    const intent = AndroidIntent(action: 'android.settings.SOUND_SETTINGS');
    await intent.launch();
  }

  static Future<bool> canScheduleExact() async {
    return await Permission.scheduleExactAlarm.isGranted;
  }

  static Future<void> openExactAlarmSettings() async {
    await Permission.scheduleExactAlarm.request();
  }

  static Future<void> _requestBatteryOptimizationExemption() async {
    try {
      const channel = MethodChannel('yakbom/battery');
      await channel.invokeMethod('requestIgnoreBatteryOptimizations');
    } catch (_) {}
  }

  static Future<void> _showLocal(RemoteMessage message) async {
    final n = message.notification;
    if (n == null) return;
    final enabled = await PrefsService.loadNotificationEnabled();
    if (!enabled) return;
    await _local.show(
      id: n.hashCode,
      title: n.title,
      body: n.body,
      notificationDetails: _notificationDetails,
    );
  }
}
