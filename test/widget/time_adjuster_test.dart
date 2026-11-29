import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seniorcare/widgets/time_adjuster.dart';

Widget host(ValueChanged<int> onAdjust, {double textScale = 1.0}) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      // 화면의 카드 안쪽 폭과 비슷하게
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(34),
          child: TimeAdjuster(time: '08:00', onAdjust: onAdjust),
        ),
      ),
    );

void main() {
  testWidgets('한글 표기 버튼 4개와 시간이 보인다', (tester) async {
    await tester.pumpWidget(host((_) {}));
    expect(find.text('08:00'), findsOneWidget);
    for (final label in ['-1시간', '-30분', '+30분', '+1시간']) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('버튼마다 조절할 분이 전달된다', (tester) async {
    final deltas = <int>[];
    await tester.pumpWidget(host(deltas.add));
    for (final label in ['-1시간', '-30분', '+30분', '+1시간']) {
      await tester.tap(find.text(label));
    }
    expect(deltas, [-60, -30, 30, 60]);
  });

  testWidgets('작은 화면 + 글씨 1.5배에서도 넘치지 않고 버튼 높이 48 이상', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host((_) {}, textScale: 1.5));

    expect(tester.takeException(), isNull);
    final button = find.ancestor(
        of: find.text('-1시간'), matching: find.byType(InkWell));
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
  });
}
