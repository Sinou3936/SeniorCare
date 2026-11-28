import 'package:flutter/material.dart';

const _titleStyle = TextStyle(fontSize: 22, fontWeight: FontWeight.bold);
const _bodyStyle = TextStyle(fontSize: 18, height: 1.5);
const _actionStyle = TextStyle(fontSize: 18);

/// 전에 쓰던 계정을 불러올지 확인. 불러오기를 누르면 true.
Future<bool> showReplaceConfirmDialog(
  BuildContext context, {
  String message = '그때 기록을 불러올까요?\n지금 이 폰에 입력한 약과 예약은\n안 보이게 돼요.',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('전에 쓰던 계정이에요', style: _titleStyle),
      content: Text(message, style: _bodyStyle),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('취소', style: _actionStyle),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('불러오기', style: _actionStyle),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// 확인 버튼 하나짜리 안내 창
Future<void> showNoticeDialog(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: _titleStyle),
      content: Text(message, style: _bodyStyle),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('확인', style: _actionStyle),
        ),
      ],
    ),
  );
}

/// [action] 이 끝날 때까지 화면을 막고 로딩 표시
Future<T> runWithLoading<T>(
    BuildContext context, Future<T> Function() action) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator(color: Colors.white)),
    ),
  );
  try {
    return await action();
  } finally {
    navigator.pop();
  }
}
