import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seniorcare/screens/mode_select_screen.dart';

void main() {
  testWidgets('첫 화면: 모드 버튼 두 개와 "전에 쓰던 기록 불러오기" 링크', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ModeSelectScreen()));

    expect(find.text('내 건강 관리'), findsOneWidget);
    expect(find.text('가족 복용 확인'), findsOneWidget);
    expect(find.text('전에 쓰던 기록 불러오기 ›'), findsOneWidget);
  });

  testWidgets('작은 화면 + 글씨 1.5배에서도 넘치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
      home: const ModeSelectScreen(),
    ));

    expect(tester.takeException(), isNull);
  });
}
