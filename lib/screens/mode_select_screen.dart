import 'dart:async';
import 'package:flutter/material.dart';
import 'senior/senior_main_screen.dart';
import 'family/family_code_input_screen.dart';
import 'family/family_main_screen.dart';
import '../services/account_restore.dart';
import '../services/account_switch.dart';
import '../services/auth_service.dart';
import '../services/connectivity_service.dart';
import '../services/firestore_service.dart';
import '../services/prefs_service.dart';
import '../utils/tap_guard.dart';
import '../widgets/restore_dialogs.dart';

class ModeSelectScreen extends StatelessWidget {
  const ModeSelectScreen({super.key});

  static final _guard = TapGuard();

  /// "전에 쓰던 기록 불러오기". 불러온 기록이 없으면 지금 데이터는 건드리지 않는다.
  Future<void> _restore(BuildContext context) async {
    if (!await ensureOnline(context,
        message: '기록을 불러오려면\nWi-Fi나 데이터 연결이 필요해요.')) {
      return;
    }
    try {
      await AuthService.signInAnonymously(); // 오프라인 첫 실행이었다면 여기서 로그인
    } catch (_) {}
    if (!context.mounted) return;

    final outcome = await restoreFromGoogle(
      alreadyLinked: AuthService.isLinkedWithGoogle,
      link: AuthService.linkWithGoogle,
      unlink: AuthService.unlinkGoogle,
      confirmReplace: () async {
        var hasData = true;
        try {
          hasData = await FirestoreService.hasUserData();
        } catch (_) {}
        if (!hasData) return true; // 잃을 게 없으면 묻지 않음
        if (!context.mounted) return false;
        return showReplaceConfirmDialog(context);
      },
      switchAccount: () async {
        if (!context.mounted) return false;
        return runWithLoading(context, switchToExistingAccount);
      },
    );
    if (!context.mounted) return;

    final notice = switch (outcome) {
      RestoreOutcome.restored => (
          '기록을 불러왔어요',
          '이제 쓰시던 방식을\n골라주세요.'
        ),
      RestoreOutcome.notFound => (
          '저장된 기록이 없어요',
          '이 Google 계정으로 연결한\n적이 없어요.\n다른 계정인지 확인해 주세요.'
        ),
      RestoreOutcome.alreadyLinked => (
          '이미 연결돼 있어요',
          '지금 Google 계정이 연결돼 있어요.\n쓰시던 방식을 골라주세요.'
        ),
      RestoreOutcome.error => ('불러오지 못했어요', '잠시 후 다시 시도해주세요.'),
      RestoreOutcome.cancelled || RestoreOutcome.declined => null,
    };
    if (notice != null) {
      await showNoticeDialog(context, title: notice.$1, message: notice.$2);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE8896A),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: MediaQuery.of(context).size.height -
                  MediaQuery.of(context).padding.top -
                  MediaQuery.of(context).padding.bottom,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
              const Icon(Icons.favorite_rounded, color: Colors.white, size: 72),
              const SizedBox(height: 16),
              const Text(
                '약봄',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 40,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '건강한 하루를 함께해요',
                style: TextStyle(color: Colors.white70, fontSize: 18),
              ),
              const SizedBox(height: 64),
              _ModeButton(
                icon: Icons.elderly,
                label: '내 건강 관리',
                subtitle: '약 복용 · 병원 예약',
                color: Colors.white,
                textColor: const Color(0xFFE8896A),
                onTap: () => _guard.run(() async {
                  await PrefsService.saveMode('senior');
                  // 불러온 기록이 있으면 알람을 다시 건다 (화면 전환은 막지 않음)
                  unawaited(rescheduleAlarmsFromServer());
                  if (context.mounted) {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const SeniorMainScreen()),
                    );
                  }
                }),

              ),
              const SizedBox(height: 20),
              _ModeButton(
                icon: Icons.family_restroom,
                label: '가족 복용 확인',
                subtitle: '부모님 복용 현황 확인',
                color: Colors.white24,
                textColor: Colors.white,
                border: Border.all(color: Colors.white, width: 2),
                onTap: () => _guard.run(() async {
                  // 가족 모드는 온라인 필수 — 진입 전(코드 입력 가기 전)에 차단
                  if (!await ensureOnline(context,
                      message:
                          '가족 모드는 부모님의 복약 현황을 실시간으로 확인해야 해서\nWi-Fi나 데이터 연결이 필요해요.')) {
                    return;
                  }
                  // 이미 부모님과 연결된 계정(불러온 기록 포함)이면 코드 입력 없이 바로
                  String? seniorUid;
                  try {
                    seniorUid = await FirestoreService.getLinkedSeniorUid();
                  } catch (_) {}
                  if (seniorUid != null) {
                    await PrefsService.saveLinkedSeniorUid(seniorUid);
                    await PrefsService.saveMode('family');
                    if (!context.mounted) return;
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const FamilyMainScreen()),
                    );
                    return;
                  }
                  if (!context.mounted) return;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const FamilyCodeInputScreen()),
                  );
                }),
              ),
              const SizedBox(height: 20),
              TextButton(
                onPressed: () => _guard.run(() => _restore(context)),
                child: const Text(
                  '전에 쓰던 기록 불러오기 ›',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    decoration: TextDecoration.underline,
                    decorationColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final Color textColor;
  final BoxBorder? border;
  final VoidCallback onTap;

  const _ModeButton({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    required this.textColor,
    this.border,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 24),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
          border: border,
        ),
        child: Column(
          children: [
            Icon(icon, size: 52, color: textColor),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(fontSize: 15, color: textColor.withValues(alpha:0.7)),
            ),
          ],
        ),
      ),
    );
  }
}
