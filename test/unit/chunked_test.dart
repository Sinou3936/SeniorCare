import 'package:flutter_test/flutter_test.dart';
import 'package:seniorcare/utils/chunked.dart';

void main() {
  group('chunked', () {
    test('빈 목록은 묶음이 없다', () {
      expect(chunked(<int>[], 400), isEmpty);
    });

    test('크기 이하면 한 묶음', () {
      expect(chunked([1, 2, 3], 3), [
        [1, 2, 3]
      ]);
    });

    test('넘치면 순서대로 나누고 빠지는 항목이 없다', () {
      final items = List.generate(901, (i) => i);
      final parts = chunked(items, 400);
      expect(parts.map((p) => p.length), [400, 400, 101]);
      expect(parts.expand((p) => p), items);
    });
  });
}
